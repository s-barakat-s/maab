[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
    [string]$FlutterSdkPath,
    [string]$AndroidSdkPath,
    [string]$JdkPath,
    [string]$GitPath,
    [switch]$UseFvm,
    [switch]$ConfigureLocalProperties,
    [switch]$InstallMissingAndroidPackages,
    [switch]$AcceptAndroidLicenses,
    [switch]$IncludeDeploymentTools,
    [switch]$RestoreDependencies
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:RepositoryRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$script:ManifestPath = Join-Path $PSScriptRoot 'environment.lock.json'
$script:LocalPropertiesPath = Join-Path $script:RepositoryRoot 'android\local.properties'

function Read-EnvironmentManifest {
    if (-not (Test-Path -LiteralPath $script:ManifestPath -PathType Leaf)) {
        throw "Environment manifest is missing: $script:ManifestPath"
    }
    try {
        return Get-Content -Raw -LiteralPath $script:ManifestPath | ConvertFrom-Json
    }
    catch {
        throw "Environment manifest is not valid JSON: $($_.Exception.Message)"
    }
}

function Get-CommandPath {
    param([Parameter(Mandatory = $true)][string]$Name)

    $command = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($null -eq $command) { return $null }
    return $command.Source
}

function Resolve-ExistingDirectory {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Description
    )

    $expanded = [Environment]::ExpandEnvironmentVariables($Path)
    if (-not (Test-Path -LiteralPath $expanded -PathType Container)) {
        throw "$Description does not exist: $expanded"
    }
    return (Resolve-Path -LiteralPath $expanded).Path
}

function Get-FlutterSdkRoot {
    param(
        [string]$ExplicitPath,
        [switch]$PreferFvm
    )

    if (-not [string]::IsNullOrWhiteSpace($ExplicitPath)) {
        return Resolve-ExistingDirectory -Path $ExplicitPath -Description 'Explicit Flutter SDK path'
    }

    if ($PreferFvm) {
        $fvmSdk = Join-Path $script:RepositoryRoot '.fvm\flutter_sdk'
        if (Test-Path -LiteralPath $fvmSdk -PathType Container) {
            return (Resolve-Path -LiteralPath $fvmSdk).Path
        }
        throw @"
FVM was requested, but this repository has no local FVM SDK link.
Install FVM separately, then explicitly run: fvm install $($script:Manifest.flutter.version)
FVM is optional; alternatively pass -FlutterSdkPath <path> or place the exact SDK on PATH.
"@
    }

    if (-not [string]::IsNullOrWhiteSpace($env:FLUTTER_ROOT) -and
        (Test-Path -LiteralPath $env:FLUTTER_ROOT -PathType Container)) {
        return (Resolve-Path -LiteralPath $env:FLUTTER_ROOT).Path
    }

    $flutterCommand = Get-CommandPath -Name 'flutter.bat'
    if ($null -eq $flutterCommand) {
        $flutterCommand = Get-CommandPath -Name 'flutter'
    }
    if ($null -ne $flutterCommand) {
        return (Split-Path -Parent (Split-Path -Parent $flutterCommand))
    }

    throw @"
No Flutter SDK was found. MAAB requires Flutter $($script:Manifest.flutter.version)
at framework revision $($script:Manifest.flutter.frameworkRevision).
Download the official Windows SDK archive from https://docs.flutter.dev/get-started/install/windows,
extract it to a user-writable directory, and rerun with -FlutterSdkPath <path>.
You may instead install FVM separately and use -UseFvm; FVM is never required.
Do not run flutter upgrade.
"@
}

function Assert-FlutterIdentity {
    param([Parameter(Mandatory = $true)][string]$SdkRoot)

    $metadataPath = Join-Path $SdkRoot 'bin\cache\flutter.version.json'
    $dartVersionPath = Join-Path $SdkRoot 'bin\cache\dart-sdk\version'
    $flutterExecutable = Join-Path $SdkRoot 'bin\flutter.bat'
    $dartExecutable = Join-Path $SdkRoot 'bin\dart.bat'

    foreach ($requiredFile in @($metadataPath, $dartVersionPath, $flutterExecutable, $dartExecutable)) {
        if (-not (Test-Path -LiteralPath $requiredFile -PathType Leaf)) {
            throw "Flutter SDK is incomplete; required file is missing: $requiredFile"
        }
    }

    try {
        $metadata = Get-Content -Raw -LiteralPath $metadataPath | ConvertFrom-Json
    }
    catch {
        throw "Cannot read Flutter version metadata at ${metadataPath}: $($_.Exception.Message)"
    }

    $expected = $script:Manifest.flutter
    $git = if (-not [string]::IsNullOrWhiteSpace($GitPath)) {
        $expandedGit = [Environment]::ExpandEnvironmentVariables($GitPath)
        if (Test-Path -LiteralPath $expandedGit -PathType Leaf) { (Resolve-Path -LiteralPath $expandedGit).Path } else { $expandedGit }
    } else { Get-CommandPath -Name 'git.exe' }
    if ($null -eq $git) { $git = Get-CommandPath -Name 'git' }
    if ($null -eq $git) {
        throw 'Git is required to establish the Flutter SDK checkout revision independently.'
    }
    $headResult = Invoke-CapturedNative -Executable $git -Arguments @('-C', $SdkRoot, 'rev-parse', 'HEAD')
    $actualHead = ($headResult.StdOut -join [Environment]::NewLine).Trim()
    if ($headResult.ExitCode -ne 0 -or $actualHead -notmatch '^[0-9a-fA-F]{40}$') {
        throw "Flutter SDK Git revision could not be independently established at $SdkRoot. $($headResult.StdErr -join ' ')"
    }
    if ($actualHead -ne [string]$expected.frameworkRevision) {
        throw "Flutter SDK Git HEAD mismatch. Expected '$($expected.frameworkRevision)', found '$actualHead'. Cached metadata cannot override this failure."
    }

    $statusResult = Invoke-CapturedNative -Executable $git -Arguments @('-C', $SdkRoot, 'status', '--porcelain', '--untracked-files=no')
    $trackedStatus = ($statusResult.StdOut -join [Environment]::NewLine).Trim()
    if ($statusResult.ExitCode -ne 0) {
        throw "Flutter SDK tracked-file state could not be inspected. $($statusResult.StdErr -join ' ')"
    }
    if (-not [string]::IsNullOrWhiteSpace($trackedStatus)) {
        throw "Flutter SDK has tracked modifications that invalidate the authoritative baseline: $trackedStatus"
    }

    $checks = @(
        @('Flutter version', [string]$metadata.frameworkVersion, [string]$expected.version),
        @('Flutter channel', [string]$metadata.channel, [string]$expected.channel),
        @('Flutter framework revision', [string]$metadata.frameworkRevision, [string]$expected.frameworkRevision),
        @('Flutter engine revision', [string]$metadata.engineRevision, [string]$expected.engineRevision),
        @('Dart version', [string]$metadata.dartSdkVersion, [string]$expected.dartVersion)
    )
    foreach ($check in $checks) {
        if ($check[1] -ne $check[2]) {
            throw "$($check[0]) mismatch. Expected '$($check[2])', found '$($check[1])' in $SdkRoot."
        }
    }

    $dartVersion = (Get-Content -Raw -LiteralPath $dartVersionPath).Trim()
    if ($dartVersion -ne [string]$expected.dartVersion) {
        throw "Bundled Dart version mismatch. Expected '$($expected.dartVersion)', found '$dartVersion'."
    }

    Write-Host "PASS Flutter SDK Git HEAD independently verified: $actualHead"
    Write-Host 'PASS Flutter SDK has no tracked modifications.'
    Write-Host "PASS Flutter $($expected.version), Dart $($expected.dartVersion), engine $($expected.engineRevision)"
    return [pscustomobject]@{
        Root = $SdkRoot
        FlutterExecutable = $flutterExecutable
        DartExecutable = $dartExecutable
    }
}

function ConvertFrom-JavaPropertyPath {
    param([string]$Value)
    if ($null -eq $Value) { return $null }
    return $Value.Trim().Replace('\:', ':').Replace('\\', '\')
}

function ConvertTo-JavaPropertyPath {
    param([Parameter(Mandatory = $true)][string]$Value)
    return $Value.Replace('\', '\\')
}

function Get-LocalProperty {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Name
    )
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    foreach ($line in Get-Content -LiteralPath $Path) {
        if ($line -match ('^\s*' + [Regex]::Escape($Name) + '\s*=(.*)$')) {
            return ConvertFrom-JavaPropertyPath -Value $Matches[1]
        }
    }
    return $null
}

function Get-AndroidSdkRoot {
    param([string]$ExplicitPath)

    if (-not [string]::IsNullOrWhiteSpace($ExplicitPath)) {
        return Resolve-ExistingDirectory -Path $ExplicitPath -Description 'Explicit Android SDK path'
    }

    foreach ($candidate in @(
        $env:ANDROID_SDK_ROOT,
        $env:ANDROID_HOME,
        (Get-LocalProperty -Path $script:LocalPropertiesPath -Name 'sdk.dir')
    )) {
        if (-not [string]::IsNullOrWhiteSpace($candidate) -and
            (Test-Path -LiteralPath $candidate -PathType Container)) {
            return (Resolve-Path -LiteralPath $candidate).Path
        }
    }

    throw @"
No Android SDK was found. Install the official Android SDK command-line tools or Android Studio,
then rerun with -AndroidSdkPath <path>. Required package IDs are listed in
scripts/environment.lock.json. The script will not install an SDK or change global PATH.
"@
}

function Test-AndroidPackage {
    param(
        [Parameter(Mandatory = $true)][string]$SdkRoot,
        [Parameter(Mandatory = $true)][string]$PackageId
    )
    $segments = $PackageId -split ';'
    $path = $SdkRoot
    foreach ($segment in $segments) { $path = Join-Path $path $segment }
    return Test-Path -LiteralPath $path -PathType Container
}

function Find-SdkManager {
    param([Parameter(Mandatory = $true)][string]$SdkRoot)

    $latest = Join-Path $SdkRoot 'cmdline-tools\latest\bin\sdkmanager.bat'
    if (Test-Path -LiteralPath $latest -PathType Leaf) { return $latest }
    $root = Join-Path $SdkRoot 'cmdline-tools'
    if (Test-Path -LiteralPath $root -PathType Container) {
        $candidate = Get-ChildItem -LiteralPath $root -Directory |
            Sort-Object Name -Descending |
            ForEach-Object { Join-Path $_.FullName 'bin\sdkmanager.bat' } |
            Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
            Select-Object -First 1
        if ($null -ne $candidate) { return $candidate }
    }
    return $null
}

function Get-GradleJavaOverrides {
    $paths = @(
        (Join-Path $script:RepositoryRoot 'android\gradle.properties'),
        (Join-Path ([Environment]::GetFolderPath('UserProfile')) '.gradle\gradle.properties')
    )
    $overrides = @()
    foreach ($path in $paths) {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        foreach ($line in Get-Content -LiteralPath $path) {
            if ($line -match '^\s*org\.gradle\.java\.home\s*=\s*(.+?)\s*$') {
                $overrides += [pscustomobject]@{ Source = $path; Home = $Matches[1].Replace('\\:', ':').Replace('\\\\', '\') }
            }
        }
    }
    foreach ($criteriaPath in @(
        (Join-Path $script:RepositoryRoot 'android\gradle\gradle-daemon-jvm.properties'),
        (Join-Path ([Environment]::GetFolderPath('UserProfile')) '.gradle\gradle-daemon-jvm.properties')
    )) {
        if (Test-Path -LiteralPath $criteriaPath -PathType Leaf) {
            $overrides += [pscustomobject]@{ Source = $criteriaPath; Home = '<Gradle daemon JVM criteria>' }
        }
    }
    return $overrides
}

function Assert-EffectiveFlutterJava {
    param(
        [Parameter(Mandatory = $true)][pscustomobject]$Flutter,
        [string]$RequestedJdk
    )

    $doctor = Invoke-CapturedNative -Executable $Flutter.FlutterExecutable -Arguments @('--suppress-analytics', 'doctor', '-v')
    $doctorText = (@($doctor.StdOut) + @($doctor.StdErr)) -join [Environment]::NewLine
    if ($doctor.ExitCode -ne 0) {
        throw "The resolved Flutter executable could not report its effective JDK (exit $($doctor.ExitCode)): $doctorText"
    }
    $match = [Regex]::Match($doctorText, 'Java binary at:\s*(.+?java(?:\.exe)?)\s*$', [Text.RegularExpressions.RegexOptions]::Multiline)
    if (-not $match.Success) {
        throw 'Flutter doctor did not report an effective Java binary; build JDK selection cannot be established reliably.'
    }
    $javaPath = $match.Groups[1].Value.Trim()
    if (-not (Test-Path -LiteralPath $javaPath -PathType Leaf) -and
        (Test-Path -LiteralPath ($javaPath + '.exe') -PathType Leaf)) {
        $javaPath += '.exe'
    }
    if (-not (Test-Path -LiteralPath $javaPath -PathType Leaf)) {
        throw "Flutter reported an effective Java binary that does not exist: $javaPath"
    }
    $javaPath = (Resolve-Path -LiteralPath $javaPath).Path

    if (-not [string]::IsNullOrWhiteSpace($RequestedJdk)) {
        $requestedRoot = Resolve-ExistingDirectory -Path $RequestedJdk -Description 'Explicit JDK path'
        $requestedJava = Join-Path $requestedRoot 'bin\java.exe'
        if (-not (Test-Path -LiteralPath $requestedJava -PathType Leaf)) {
            throw "Explicit JDK has no bin\java.exe: $requestedRoot"
        }
        $requestedJava = (Resolve-Path -LiteralPath $requestedJava).Path
        if ($requestedJava.TrimEnd('\') -ne $javaPath.TrimEnd('\')) {
            throw "Requested JDK '$requestedJava' differs from Flutter-selected JDK '$javaPath'. -JdkPath is an assertion and never changes persistent Flutter configuration."
        }
    }

    foreach ($override in @(Get-GradleJavaOverrides)) {
        if ($override.Home -eq '<Gradle daemon JVM criteria>') {
            throw "A Gradle daemon JVM criteria file may override Flutter's selected JDK: $($override.Source). Effective build selection is ambiguous."
        }
        $overrideJava = Join-Path ([Environment]::ExpandEnvironmentVariables($override.Home)) 'bin\java.exe'
        if (-not (Test-Path -LiteralPath $overrideJava -PathType Leaf)) {
            throw "Gradle JVM override in '$($override.Source)' points to a missing Java executable: $overrideJava"
        }
        $overrideJava = (Resolve-Path -LiteralPath $overrideJava).Path
        if ($overrideJava.TrimEnd('\') -ne $javaPath.TrimEnd('\')) {
            throw "Gradle JVM override in '$($override.Source)' selects '$overrideJava', not Flutter's '$javaPath'."
        }
        Write-Host "PASS Gradle JVM override agrees with Flutter-selected JDK: $($override.Source)"
    }

    $versionResult = Invoke-CapturedNative -Executable $javaPath -Arguments @('-version')
    $versionText = (@($versionResult.StdOut) + @($versionResult.StdErr)) -join ' '
    if ($versionResult.ExitCode -ne 0 -or $versionText -notmatch '(?:openjdk|java) version\s+"?([0-9]+(?:\.[0-9]+){0,3})') {
        throw "Could not determine the effective Flutter Java version at $javaPath."
    }
    $actualVersion = $Matches[1]
    $major = [int]($actualVersion -split '\.')[0]
    $requiredMajor = [int]$script:Manifest.java.buildRuntimePolicy.requiredMajor
    if ($major -ne $requiredMajor) {
        throw "Flutter-selected build Java major must be $requiredMajor; found $actualVersion at $javaPath."
    }
    if ($actualVersion -ne [string]$script:Manifest.java.buildRuntimePolicy.referenceVersion) {
        Write-Warning "Flutter-selected Java $actualVersion is allowed because it is Java $requiredMajor, but the reference JBR patch is $($script:Manifest.java.buildRuntimePolicy.referenceVersion)."
    } else {
        Write-Host "PASS Flutter-selected JDK matches reference Java $actualVersion."
    }
    Write-Host "PASS Effective Flutter build Java: $javaPath"
    return [pscustomobject]@{ JavaExecutable = $javaPath; Version = $actualVersion; DoctorOutput = $doctorText }
}

function Update-LocalProperties {
    param(
        [Parameter(Mandatory = $true)][string]$FlutterRoot,
        [Parameter(Mandatory = $true)][string]$AndroidRoot
    )

    $currentFlutter = Get-LocalProperty -Path $script:LocalPropertiesPath -Name 'flutter.sdk'
    $currentAndroid = Get-LocalProperty -Path $script:LocalPropertiesPath -Name 'sdk.dir'
    $flutterMatches = -not [string]::IsNullOrWhiteSpace($currentFlutter) -and
        ([System.IO.Path]::GetFullPath($currentFlutter).TrimEnd('\') -eq $FlutterRoot.TrimEnd('\'))
    $androidMatches = -not [string]::IsNullOrWhiteSpace($currentAndroid) -and
        ([System.IO.Path]::GetFullPath($currentAndroid).TrimEnd('\') -eq $AndroidRoot.TrimEnd('\'))
    if ($flutterMatches -and $androidMatches) {
        Write-Host "PASS android/local.properties already matches the selected SDKs."
        return
    }

    $desired = [ordered]@{
        'sdk.dir' = ConvertTo-JavaPropertyPath -Value $AndroidRoot
        'flutter.sdk' = ConvertTo-JavaPropertyPath -Value $FlutterRoot
    }
    $lines = @()
    if (Test-Path -LiteralPath $script:LocalPropertiesPath -PathType Leaf) {
        $lines = @(Get-Content -LiteralPath $script:LocalPropertiesPath)
    }

    foreach ($key in $desired.Keys) {
        $found = $false
        for ($index = 0; $index -lt $lines.Count; $index++) {
            if ($lines[$index] -match ('^\s*' + [Regex]::Escape($key) + '\s*=')) {
                $lines[$index] = "$key=$($desired[$key])"
                $found = $true
                break
            }
        }
        if (-not $found) { $lines += "$key=$($desired[$key])" }
    }

    $newContent = ($lines -join [Environment]::NewLine) + [Environment]::NewLine
    $oldContent = if (Test-Path -LiteralPath $script:LocalPropertiesPath -PathType Leaf) {
        [System.IO.File]::ReadAllText($script:LocalPropertiesPath)
    } else { '' }

    if ($newContent -eq $oldContent) { return }
    if (-not $ConfigureLocalProperties) {
        Write-Warning "android/local.properties needs an update. Rerun with -ConfigureLocalProperties to approve this ignored local-file change."
        return
    }
    if ($PSCmdlet.ShouldProcess($script:LocalPropertiesPath, 'Update ignored machine-local SDK paths')) {
        $parent = Split-Path -Parent $script:LocalPropertiesPath
        if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
            [System.IO.Directory]::CreateDirectory($parent) | Out-Null
        }
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($script:LocalPropertiesPath, $newContent, $utf8NoBom)
        Write-Host "UPDATED $script:LocalPropertiesPath"
    }
}

function ConvertTo-NativeArgument {
    param([AllowEmptyString()][string]$Value)

    if ($Value.Length -gt 0 -and $Value -notmatch '[\s"]') { return $Value }
    $builder = New-Object System.Text.StringBuilder
    [void]$builder.Append('"')
    $backslashes = 0
    foreach ($character in $Value.ToCharArray()) {
        if ($character -eq '\') {
            $backslashes++
            continue
        }
        if ($character -eq '"') {
            if ($backslashes -gt 0) { [void]$builder.Append(('\' * ($backslashes * 2))) }
            [void]$builder.Append('\"')
            $backslashes = 0
            continue
        }
        if ($backslashes -gt 0) {
            [void]$builder.Append(('\' * $backslashes))
            $backslashes = 0
        }
        [void]$builder.Append($character)
    }
    if ($backslashes -gt 0) { [void]$builder.Append(('\' * ($backslashes * 2))) }
    [void]$builder.Append('"')
    return $builder.ToString()
}

function ConvertFrom-NativeText {
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return @() }
    return @($Text.TrimEnd("`r", "`n") -split "`r?`n")
}

function Invoke-CapturedNative {
    param(
        [Parameter(Mandatory = $true)][string]$Executable,
        [string[]]$Arguments = @()
    )

    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = $Executable
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    if ($null -ne $startInfo.PSObject.Properties['ArgumentList']) {
        foreach ($argument in $Arguments) { [void]$startInfo.ArgumentList.Add([string]$argument) }
    } else {
        $startInfo.Arguments = (($Arguments | ForEach-Object { ConvertTo-NativeArgument -Value ([string]$_) }) -join ' ')
    }

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $startInfo
    try {
        if (-not $process.Start()) { throw "Process did not start: $Executable" }
        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        $stdout = $stdoutTask.Result
        $stderr = $stderrTask.Result
        $exitCode = $process.ExitCode
    }
    finally {
        $process.Dispose()
    }
    $stdoutLines = @(ConvertFrom-NativeText -Text $stdout)
    $stderrLines = @(ConvertFrom-NativeText -Text $stderr)
    return [pscustomobject]@{
        ExitCode = $exitCode
        StdOut = $stdoutLines
        StdErr = $stderrLines
        Output = @($stdoutLines) + @($stderrLines)
    }
}

function Invoke-NativeChecked {
    param(
        [Parameter(Mandatory = $true)][string]$Executable,
        [string[]]$Arguments = @(),
        [Parameter(Mandatory = $true)][string]$Description
    )
    $result = Invoke-CapturedNative -Executable $Executable -Arguments $Arguments
    foreach ($line in $result.StdOut) { Write-Host $line }
    foreach ($line in $result.StdErr) { [Console]::Error.WriteLine($line) }
    if ($result.ExitCode -ne 0) {
        throw "$Description failed with exit code $($result.ExitCode)."
    }
    return $result
}

function Assert-DependencyLockClean {
    $git = if (-not [string]::IsNullOrWhiteSpace($GitPath)) {
        $expandedGit = [Environment]::ExpandEnvironmentVariables($GitPath)
        if (Test-Path -LiteralPath $expandedGit -PathType Leaf) { (Resolve-Path -LiteralPath $expandedGit).Path } else { $expandedGit }
    } else { Get-CommandPath -Name 'git.exe' }
    if ($null -eq $git) { $git = Get-CommandPath -Name 'git' }
    if ($null -eq $git) { throw 'Git is required to validate the approved pubspec.lock.' }

    $statusResult = Invoke-CapturedNative -Executable $git -Arguments @(
        '-C', $script:RepositoryRoot, 'status', '--porcelain', '--',
        [string]$script:Manifest.dependencies.lockFile
    )
    if ($statusResult.ExitCode -ne 0) {
        throw "Git could not inspect pubspec.lock: $($statusResult.StdErr -join ' ')"
    }
    if (-not [string]::IsNullOrWhiteSpace(($statusResult.StdOut -join [Environment]::NewLine))) {
        throw @"
Dependency restoration is blocked because pubspec.lock differs from the committed baseline.
The project owner must decide whether the existing lock change is authoritative.
No dependency command was run and pubspec.lock was not modified.
"@
    }
    return $git
}

function Restore-DependenciesFromLock {
    param([Parameter(Mandatory = $true)][pscustomobject]$Flutter)

    $git = Assert-DependencyLockClean
    $lockPath = Join-Path $script:RepositoryRoot $script:Manifest.dependencies.lockFile
    $beforeResult = Invoke-CapturedNative -Executable $git -Arguments @(
        '-C', $script:RepositoryRoot, 'hash-object', '--', $lockPath
    )
    $beforeHash = ($beforeResult.StdOut -join [Environment]::NewLine).Trim()
    if ($beforeResult.ExitCode -ne 0) {
        throw "Could not hash pubspec.lock before dependency restoration: $($beforeResult.StdErr -join ' ')"
    }

    if ($PSCmdlet.ShouldProcess($script:RepositoryRoot, 'Restore dependencies with the committed lockfile')) {
        Push-Location $script:RepositoryRoot
        try {
            Invoke-NativeChecked -Executable $Flutter.FlutterExecutable `
                -Arguments @('pub', 'get', '--enforce-lockfile') `
                -Description 'Locked dependency restoration'
        }
        finally { Pop-Location }

        $afterResult = Invoke-CapturedNative -Executable $git -Arguments @(
            '-C', $script:RepositoryRoot, 'hash-object', '--', $lockPath
        )
        $afterHash = ($afterResult.StdOut -join [Environment]::NewLine).Trim()
        if ($afterResult.ExitCode -ne 0 -or $afterHash -ne $beforeHash) {
            throw 'pubspec.lock changed during restoration; stop and ask the project owner to review it.'
        }
        Write-Host 'PASS Dependencies restored without changing pubspec.lock.'
    }
}

try {
    $script:Manifest = Read-EnvironmentManifest
    if ([string]$script:Manifest.schemaVersion -ne '1.1') {
        throw "Unsupported environment manifest schema: $($script:Manifest.schemaVersion)"
    }
    if ($InstallMissingAndroidPackages -and $AcceptAndroidLicenses) {
        throw 'Package installation and license acceptance must be separate explicit actions. Run them in separate setup invocations.'
    }

    Write-Host "MAAB setup using $script:ManifestPath"
    Write-Host "Repository: $script:RepositoryRoot"

    $flutterRoot = Get-FlutterSdkRoot -ExplicitPath $FlutterSdkPath -PreferFvm:$UseFvm
    $flutter = Assert-FlutterIdentity -SdkRoot $flutterRoot
    $effectiveJava = Assert-EffectiveFlutterJava -Flutter $flutter -RequestedJdk $JdkPath
    $androidRoot = Get-AndroidSdkRoot -ExplicitPath $AndroidSdkPath
    Write-Host "PASS Android SDK resolved: $androidRoot"

    Update-LocalProperties -FlutterRoot $flutter.Root -AndroidRoot $androidRoot

    $requiredPackages = @($script:Manifest.android.requiredBuildPackages)
    if ($IncludeDeploymentTools) {
        $requiredPackages += [string]$script:Manifest.android.deploymentPackage
    }
    $missingPackages = @($requiredPackages | Where-Object {
        -not (Test-AndroidPackage -SdkRoot $androidRoot -PackageId $_)
    })

    if ($missingPackages.Count -eq 0) {
        Write-Host 'PASS All requested Android SDK packages are installed.'
    }
    elseif (-not $InstallMissingAndroidPackages) {
        $packageList = $missingPackages -join ', '
        throw "Missing Android SDK packages: $packageList. Rerun with -InstallMissingAndroidPackages for an explicitly approved official sdkmanager flow. Accept licenses separately first with -AcceptAndroidLicenses."
    }
    else {
        $sdkManager = Find-SdkManager -SdkRoot $androidRoot
        if ($null -eq $sdkManager) {
            throw 'sdkmanager.bat is missing. Install the official Android SDK command-line tools, then rerun setup.'
        }
        $caption = "Install only these Android SDK packages: $($missingPackages -join ', ')"
        if ($PSCmdlet.ShouldProcess($androidRoot, $caption) -and
            $PSCmdlet.ShouldContinue($caption, 'Explicit Android SDK installation approval')) {
            Invoke-NativeChecked -Executable $sdkManager -Arguments $missingPackages -Description 'Android SDK package installation'
        }
    }

    if ($AcceptAndroidLicenses) {
        $sdkManager = Find-SdkManager -SdkRoot $androidRoot
        if ($null -eq $sdkManager) {
            throw 'sdkmanager.bat is missing. Install the official Android SDK command-line tools first.'
        }
        $caption = 'Open the official interactive Android SDK license acceptance flow'
        if ($PSCmdlet.ShouldProcess($androidRoot, $caption) -and
            $PSCmdlet.ShouldContinue($caption, 'Separate license acceptance approval')) {
            Invoke-NativeChecked -Executable $sdkManager -Arguments @('--licenses') -Description 'Android license acceptance'
        }
    }

    if ($RestoreDependencies) {
        Restore-DependenciesFromLock -Flutter $flutter
    }
    else {
        Write-Host 'SKIP Dependency restoration was not requested.'
    }

    Write-Host 'Setup checks completed. No software was upgraded and no restricted Quran resource was provisioned.'
    exit 0
}
catch {
    Write-Error $_.Exception.Message
    exit 1
}
