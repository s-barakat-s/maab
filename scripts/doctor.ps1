[CmdletBinding()]
param(
    [ValidateSet('Debug', 'Profile', 'Release', 'PrivateQuranQA')]
    [string]$Mode = 'Debug',
    [string]$Target = 'lib/main.dart',
    [string]$FlutterSdkPath,
    [string]$AndroidSdkPath,
    [string]$JdkPath,
    [string]$NodePath,
    [string]$GitPath,
    [string]$AdbPath,
    [switch]$UseFvm,
    [switch]$Deployment,
    [switch]$DeepIntegrity
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:RepositoryRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$script:ManifestPath = Join-Path $PSScriptRoot 'environment.lock.json'
$script:Results = New-Object System.Collections.ArrayList
$script:FailCount = 0
$script:WarnCount = 0

function Add-Result {
    param(
        [ValidateSet('PASS', 'WARN', 'FAIL', 'SKIP')][string]$Status,
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$Detail
    )
    $null = $script:Results.Add([pscustomobject]@{ Status = $Status; Name = $Name; Detail = $Detail })
    if ($Status -eq 'FAIL') { $script:FailCount++ }
    if ($Status -eq 'WARN') { $script:WarnCount++ }
    Write-Host ('[{0}] {1}: {2}' -f $Status, $Name, $Detail)
}

function Get-CommandPath {
    param([Parameter(Mandatory = $true)][string]$Name)
    $command = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($null -eq $command) { return $null }
    return $command.Source
}

function Resolve-ExplicitFile {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    $expanded = [Environment]::ExpandEnvironmentVariables($Path)
    if (-not (Test-Path -LiteralPath $expanded -PathType Leaf)) { return $expanded }
    return (Resolve-Path -LiteralPath $expanded).Path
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

function ConvertFrom-JavaPropertyPath {
    param([string]$Value)
    if ($null -eq $Value) { return $null }
    return $Value.Trim().Replace('\:', ':').Replace('\\', '\')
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

function Get-FlutterSdkCandidate {
    if (-not [string]::IsNullOrWhiteSpace($FlutterSdkPath)) {
        return [Environment]::ExpandEnvironmentVariables($FlutterSdkPath)
    }
    if ($UseFvm) {
        return Join-Path $script:RepositoryRoot '.fvm\flutter_sdk'
    }
    if (-not [string]::IsNullOrWhiteSpace($env:FLUTTER_ROOT)) { return $env:FLUTTER_ROOT }
    $command = Get-CommandPath -Name 'flutter.bat'
    if ($null -eq $command) { $command = Get-CommandPath -Name 'flutter' }
    if ($null -eq $command) { return $null }
    return Split-Path -Parent (Split-Path -Parent $command)
}

function Test-Flutter {
    $candidate = Get-FlutterSdkCandidate
    if ([string]::IsNullOrWhiteSpace($candidate) -or
        -not (Test-Path -LiteralPath $candidate -PathType Container)) {
        Add-Result FAIL 'Flutter SDK' "Not found. Pass -FlutterSdkPath, use an existing PATH installation, or explicitly request -UseFvm after installing $($script:Manifest.flutter.version)."
        return $null
    }
    $root = (Resolve-Path -LiteralPath $candidate).Path
    Add-Result PASS 'Flutter SDK path' $root

    $metadataPath = Join-Path $root 'bin\cache\flutter.version.json'
    $dartVersionPath = Join-Path $root 'bin\cache\dart-sdk\version'
    $flutterExecutable = Join-Path $root 'bin\flutter.bat'
    $dartExecutable = Join-Path $root 'bin\dart.bat'
    if (-not (Test-Path -LiteralPath $metadataPath -PathType Leaf)) {
        Add-Result FAIL 'Flutter metadata' "Missing $metadataPath"
        return $null
    }
    try { $metadata = Get-Content -Raw -LiteralPath $metadataPath | ConvertFrom-Json }
    catch {
        Add-Result FAIL 'Flutter metadata' $_.Exception.Message
        return $null
    }

    $expected = $script:Manifest.flutter
    $git = if (-not [string]::IsNullOrWhiteSpace($GitPath)) {
        Resolve-ExplicitFile -Path $GitPath
    } else { Get-CommandPath -Name 'git.exe' }
    if ($null -eq $git) { $git = Get-CommandPath -Name 'git' }
    if ([string]::IsNullOrWhiteSpace($git) -or -not (Test-Path -LiteralPath $git -PathType Leaf)) {
        Add-Result FAIL 'Flutter SDK Git HEAD' 'Git is unavailable, so the SDK checkout revision cannot be independently established.'
    } else {
        $headResult = Invoke-CapturedNative -Executable $git -Arguments @('-C', $root, 'rev-parse', 'HEAD')
        $actualHead = ($headResult.StdOut -join [Environment]::NewLine).Trim()
        if ($headResult.ExitCode -ne 0 -or $actualHead -notmatch '^[0-9a-fA-F]{40}$') {
            Add-Result FAIL 'Flutter SDK Git HEAD' "Could not independently establish Git HEAD. $($headResult.StdErr -join ' ')"
        } elseif ($actualHead -ne [string]$expected.frameworkRevision) {
            Add-Result FAIL 'Flutter SDK Git HEAD' "Expected $($expected.frameworkRevision); found $actualHead. Matching cache metadata cannot override this failure."
        } else {
            Add-Result PASS 'Flutter SDK Git HEAD' $actualHead
        }

        $statusResult = Invoke-CapturedNative -Executable $git -Arguments @('-C', $root, 'status', '--porcelain', '--untracked-files=no')
        $trackedStatus = ($statusResult.StdOut -join [Environment]::NewLine).Trim()
        if ($statusResult.ExitCode -ne 0) {
            Add-Result FAIL 'Flutter SDK tracked state' ($statusResult.StdErr -join ' ')
        } elseif (-not [string]::IsNullOrWhiteSpace($trackedStatus)) {
            Add-Result FAIL 'Flutter SDK tracked state' "Tracked modifications invalidate the baseline: $trackedStatus"
        } else {
            Add-Result PASS 'Flutter SDK tracked state' 'No tracked modifications.'
        }
    }

    foreach ($check in @(
        @('Flutter version', [string]$metadata.frameworkVersion, [string]$expected.version),
        @('Flutter channel', [string]$metadata.channel, [string]$expected.channel),
        @('Flutter framework revision', [string]$metadata.frameworkRevision, [string]$expected.frameworkRevision),
        @('Flutter engine revision', [string]$metadata.engineRevision, [string]$expected.engineRevision),
        @('Dart version', [string]$metadata.dartSdkVersion, [string]$expected.dartVersion)
    )) {
        if ($check[1] -eq $check[2]) {
            Add-Result PASS $check[0] $check[1]
        }
        else {
            Add-Result FAIL $check[0] "Expected $($check[2]); found $($check[1]). Do not run flutter upgrade; install the pinned SDK."
        }
    }

    if (Test-Path -LiteralPath $dartVersionPath -PathType Leaf) {
        $dartVersion = (Get-Content -Raw -LiteralPath $dartVersionPath).Trim()
        if ($dartVersion -eq [string]$expected.dartVersion) {
            Add-Result PASS 'Bundled Dart SDK' $dartVersion
        } else {
            Add-Result FAIL 'Bundled Dart SDK' "Expected $($expected.dartVersion); found $dartVersion"
        }
    } else {
        Add-Result FAIL 'Bundled Dart SDK' "Missing $dartVersionPath"
    }
    foreach ($tool in @($flutterExecutable, $dartExecutable)) {
        if (-not (Test-Path -LiteralPath $tool -PathType Leaf)) {
            Add-Result FAIL 'Flutter executable' "Missing $tool"
        }
    }

    return [pscustomobject]@{
        Root = $root
        FlutterExecutable = $flutterExecutable
        DartExecutable = $dartExecutable
    }
}

function Test-FvmConfiguration {
    $fvmrc = Join-Path $script:RepositoryRoot '.fvmrc'
    if (-not (Test-Path -LiteralPath $fvmrc -PathType Leaf)) {
        Add-Result WARN 'Optional FVM configuration' '.fvmrc is missing; FVM remains optional.'
        return
    }
    try { $fvm = Get-Content -Raw -LiteralPath $fvmrc | ConvertFrom-Json }
    catch {
        Add-Result FAIL 'Optional FVM configuration' ".fvmrc is invalid JSON: $($_.Exception.Message)"
        return
    }
    if ([string]$fvm.flutter -eq [string]$script:Manifest.flutter.version) {
        Add-Result PASS 'Optional FVM configuration' "Pins Flutter $($fvm.flutter); FVM is not required."
    } else {
        Add-Result FAIL 'Optional FVM configuration' "Expected Flutter $($script:Manifest.flutter.version); found $($fvm.flutter)"
    }
    if ($null -eq (Get-CommandPath -Name 'fvm.exe') -and $null -eq (Get-CommandPath -Name 'fvm.bat')) {
        Add-Result SKIP 'FVM executable' 'Not installed or not on PATH; optional.'
    } else {
        Add-Result PASS 'FVM executable' 'Available, but not required.'
    }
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

function Get-JavaPolicyAssessment {
    param(
        [Parameter(Mandatory = $true)][string]$Version,
        [Parameter(Mandatory = $true)][int]$RequiredMajor,
        [Parameter(Mandatory = $true)][string]$ReferenceVersion
    )
    if ($Version -notmatch '^([0-9]+)(?:\.|$)') {
        return [pscustomobject]@{ Status = 'FAIL'; Detail = "Unparseable Java version '$Version'." }
    }
    $major = [int]$Matches[1]
    if ($major -ne $RequiredMajor) {
        return [pscustomobject]@{ Status = 'FAIL'; Detail = "Required effective Java major is $RequiredMajor; found $Version." }
    }
    if ($Version -eq $ReferenceVersion) {
        return [pscustomobject]@{ Status = 'PASS'; Detail = "Java $Version matches the reference JBR patch." }
    }
    return [pscustomobject]@{ Status = 'WARN'; Detail = "Java $Version is allowed because it is major $RequiredMajor; reference patch is $ReferenceVersion." }
}

function Test-Java {
    param([pscustomobject]$Flutter)

    if ($null -eq $Flutter -or -not (Test-Path -LiteralPath $Flutter.FlutterExecutable -PathType Leaf)) {
        Add-Result FAIL 'Effective Flutter build JDK' 'Cannot query Java selection because the resolved Flutter executable is unavailable.'
        return $null
    }
    $doctor = Invoke-CapturedNative -Executable $Flutter.FlutterExecutable -Arguments @('--suppress-analytics', 'doctor', '-v')
    $doctorText = (@($doctor.StdOut) + @($doctor.StdErr)) -join [Environment]::NewLine
    if ($doctor.ExitCode -ne 0) {
        Add-Result FAIL 'Effective Flutter build JDK' "Flutter doctor -v failed with exit $($doctor.ExitCode): $doctorText"
        return $null
    }
    $match = [Regex]::Match($doctorText, 'Java binary at:\s*(.+?java(?:\.exe)?)\s*$', [Text.RegularExpressions.RegexOptions]::Multiline)
    if (-not $match.Success) {
        Add-Result FAIL 'Effective Flutter build JDK' 'Flutter doctor did not report a Java binary; selection cannot be established reliably.'
        return $null
    }
    $java = $match.Groups[1].Value.Trim()
    if (-not (Test-Path -LiteralPath $java -PathType Leaf) -and
        (Test-Path -LiteralPath ($java + '.exe') -PathType Leaf)) {
        $java += '.exe'
    }
    if (-not (Test-Path -LiteralPath $java -PathType Leaf)) {
        Add-Result FAIL 'Effective Flutter build JDK' "Flutter reported a missing Java binary: $java"
        return $null
    }
    $java = (Resolve-Path -LiteralPath $java).Path
    Add-Result PASS 'Effective Flutter build JDK' "$java (established by the resolved Flutter executable)"

    $selectionLine = @($doctor.Output | Where-Object { $_ -match 'This is the JDK|This JDK is specified' } | Select-Object -First 1)
    if ($selectionLine.Count -gt 0) {
        Add-Result PASS 'Flutter JDK selection source' $selectionLine[0].Trim()
    } else {
        Add-Result WARN 'Flutter JDK selection source' 'Java binary is established, but Flutter did not describe its discovery source.'
    }

    if (-not [string]::IsNullOrWhiteSpace($JdkPath)) {
        $requestedJava = Join-Path ([Environment]::ExpandEnvironmentVariables($JdkPath)) 'bin\java.exe'
        if (-not (Test-Path -LiteralPath $requestedJava -PathType Leaf)) {
            Add-Result FAIL 'Requested JDK agreement' "Requested JDK has no bin\java.exe: $JdkPath"
        } else {
            $requestedJava = (Resolve-Path -LiteralPath $requestedJava).Path
            if ($requestedJava.TrimEnd('\') -eq $java.TrimEnd('\')) {
                Add-Result PASS 'Requested JDK agreement' 'Requested JDK matches Flutter selection.'
            } else {
                Add-Result FAIL 'Requested JDK agreement' "Requested '$requestedJava'; Flutter selects '$java'. The parameter is an assertion and does not persist configuration."
            }
        }
    } else {
        Add-Result SKIP 'Requested JDK agreement' 'No explicit -JdkPath assertion was supplied.'
    }

    $overrides = @(Get-GradleJavaOverrides)
    if ($overrides.Count -eq 0) {
        Add-Result PASS 'Gradle JVM overrides' 'No org.gradle.java.home or daemon JVM criteria override was found in project/user Gradle configuration.'
    }
    foreach ($override in $overrides) {
        if ($override.Home -eq '<Gradle daemon JVM criteria>') {
            Add-Result FAIL 'Gradle JVM overrides' "Daemon JVM criteria may override Flutter selection: $($override.Source)"
            continue
        }
        $overrideJava = Join-Path ([Environment]::ExpandEnvironmentVariables($override.Home)) 'bin\java.exe'
        if (-not (Test-Path -LiteralPath $overrideJava -PathType Leaf)) {
            Add-Result FAIL 'Gradle JVM overrides' "Override in '$($override.Source)' points to missing '$overrideJava'."
            continue
        }
        $overrideJava = (Resolve-Path -LiteralPath $overrideJava).Path
        if ($overrideJava.TrimEnd('\') -eq $java.TrimEnd('\')) {
            Add-Result PASS 'Gradle JVM overrides' "Override agrees with Flutter selection: $($override.Source)"
        } else {
            Add-Result FAIL 'Gradle JVM overrides' "'$($override.Source)' selects '$overrideJava', differing from Flutter '$java'."
        }
    }

    $result = Invoke-CapturedNative -Executable $java -Arguments @('-version')
    $text = $result.Output -join ' '
    if ($result.ExitCode -ne 0 -or $text -notmatch '(?:openjdk|java) version\s+"?([0-9]+(?:\.[0-9]+){0,3})') {
        Add-Result FAIL 'Build JDK policy' "Could not determine Java version from $java"
        return $null
    }
    $actualVersion = $Matches[1]
    $requiredMajor = [int]$script:Manifest.java.buildRuntimePolicy.requiredMajor
    $policy = Get-JavaPolicyAssessment -Version $actualVersion -RequiredMajor $requiredMajor `
        -ReferenceVersion ([string]$script:Manifest.java.buildRuntimePolicy.referenceVersion)
    Add-Result $policy.Status 'Build JDK policy' "$($policy.Detail) Runtime: $java"

    $terminalJava = Get-CommandPath -Name 'java.exe'
    if ($null -ne $terminalJava -and (Resolve-Path -LiteralPath $terminalJava).Path.TrimEnd('\') -ne $java.TrimEnd('\')) {
        Add-Result PASS 'Terminal Java separation' "Terminal Java '$terminalJava' is informational; Flutter build Java '$java' is authoritative."
    }
    return [pscustomobject]@{ JavaExecutable = $java; Version = $actualVersion; DoctorOutput = $doctorText }
}

function Get-RegexValue {
    param(
        [Parameter(Mandatory = $true)][string]$Content,
        [Parameter(Mandatory = $true)][string]$Pattern
    )
    $match = [Regex]::Match($Content, $Pattern)
    if (-not $match.Success) { return $null }
    return $match.Groups[1].Value
}

function Compare-Pin {
    param([string]$Name, [string]$Actual, [string]$Expected)
    if ([string]::IsNullOrWhiteSpace($Actual)) {
        Add-Result FAIL $Name "Could not resolve the configured value; expected $Expected."
    } elseif ($Actual -eq $Expected) {
        Add-Result PASS $Name $Actual
    } else {
        Add-Result FAIL $Name "Expected $Expected; found $Actual."
    }
}

function Test-GradleConfiguration {
    param([pscustomobject]$Flutter)
    $wrapperPath = Join-Path $script:RepositoryRoot 'android\gradle\wrapper\gradle-wrapper.properties'
    $settingsPath = Join-Path $script:RepositoryRoot 'android\settings.gradle.kts'
    $appGradlePath = Join-Path $script:RepositoryRoot 'android\app\build.gradle.kts'
    foreach ($path in @($wrapperPath, $settingsPath, $appGradlePath)) {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            Add-Result FAIL 'Gradle configuration' "Missing $path"
            return
        }
    }
    $wrapper = Get-Content -Raw -LiteralPath $wrapperPath
    $settings = Get-Content -Raw -LiteralPath $settingsPath
    $appGradle = Get-Content -Raw -LiteralPath $appGradlePath
    Compare-Pin 'Gradle wrapper' (Get-RegexValue $wrapper 'gradle-([0-9.]+)-all\.zip') ([string]$script:Manifest.gradle.wrapperVersion)
    if ($wrapper -match 'gradle-[0-9.]+-all\.zip') {
        Add-Result PASS 'Gradle distribution' 'all'
    } else {
        Add-Result FAIL 'Gradle distribution' 'Expected the all distribution.'
    }
    Compare-Pin 'Android Gradle Plugin' (Get-RegexValue $settings 'id\("com\.android\.application"\)\s+version\s+"([^"]+)"') ([string]$script:Manifest.gradle.androidGradlePlugin)
    Compare-Pin 'Kotlin Gradle Plugin' (Get-RegexValue $settings 'id\("org\.jetbrains\.kotlin\.android"\)\s+version\s+"([^"]+)"') ([string]$script:Manifest.gradle.kotlinGradlePlugin)
    Compare-Pin 'Flutter plugin loader' (Get-RegexValue $settings 'id\("dev\.flutter\.flutter-plugin-loader"\)\s+version\s+"([^"]+)"') ([string]$script:Manifest.gradle.flutterPluginLoader)

    foreach ($requiredText in @(
        'sourceCompatibility = JavaVersion.VERSION_17',
        'targetCompatibility = JavaVersion.VERSION_17',
        'jvmTarget = JavaVersion.VERSION_17.toString()',
        'compileSdk = flutter.compileSdkVersion',
        'minSdk = flutter.minSdkVersion',
        'targetSdk = flutter.targetSdkVersion',
        'ndkVersion = flutter.ndkVersion'
    )) {
        if ($appGradle.Contains($requiredText)) {
            Add-Result PASS 'Android Gradle invariant' $requiredText
        } else {
            Add-Result FAIL 'Android Gradle invariant' "Missing expected configuration: $requiredText"
        }
    }

    if ($null -ne $Flutter) {
        $extensionPath = Join-Path $Flutter.Root 'packages\flutter_tools\gradle\src\main\kotlin\FlutterExtension.kt'
        if (Test-Path -LiteralPath $extensionPath -PathType Leaf) {
            $extension = Get-Content -Raw -LiteralPath $extensionPath
            Compare-Pin 'Effective compileSdk' (Get-RegexValue $extension 'compileSdkVersion:\s*Int\s*=\s*([0-9]+)') ([string]$script:Manifest.android.compileSdk)
            Compare-Pin 'Effective targetSdk' (Get-RegexValue $extension 'targetSdkVersion:\s*Int\s*=\s*([0-9]+)') ([string]$script:Manifest.android.targetSdk)
            Compare-Pin 'Effective minSdk' (Get-RegexValue $extension 'minSdkVersion:\s*Int\s*=\s*([0-9]+)') ([string]$script:Manifest.android.minSdk)
            Compare-Pin 'Effective NDK' (Get-RegexValue $extension 'ndkVersion:\s*String\s*=\s*"([^"]+)"') ([string]$script:Manifest.android.ndkVersion)
        } else {
            Add-Result FAIL 'Flutter Android constants' "Missing $extensionPath"
        }
    }
}

function Get-AndroidSdkCandidate {
    if (-not [string]::IsNullOrWhiteSpace($AndroidSdkPath)) {
        return [Environment]::ExpandEnvironmentVariables($AndroidSdkPath)
    }
    foreach ($candidate in @(
        $env:ANDROID_SDK_ROOT,
        $env:ANDROID_HOME,
        (Get-LocalProperty -Path (Join-Path $script:RepositoryRoot 'android\local.properties') -Name 'sdk.dir')
    )) {
        if (-not [string]::IsNullOrWhiteSpace($candidate)) { return $candidate }
    }
    return $null
}

function Get-AndroidPackagePath {
    param([string]$SdkRoot, [string]$PackageId)
    $path = $SdkRoot
    foreach ($segment in ($PackageId -split ';')) { $path = Join-Path $path $segment }
    return $path
}

function Test-AndroidSdk {
    $candidate = Get-AndroidSdkCandidate
    if ([string]::IsNullOrWhiteSpace($candidate) -or
        -not (Test-Path -LiteralPath $candidate -PathType Container)) {
        Add-Result FAIL 'Android SDK' 'Not found. Pass -AndroidSdkPath or configure an existing official SDK.'
        return $null
    }
    $root = (Resolve-Path -LiteralPath $candidate).Path
    Add-Result PASS 'Android SDK path' $root
    foreach ($packageId in @($script:Manifest.android.requiredBuildPackages)) {
        $path = Get-AndroidPackagePath -SdkRoot $root -PackageId $packageId
        if (Test-Path -LiteralPath $path -PathType Container) {
            Add-Result PASS "Android package $packageId" "Present at $path"
        } else {
            Add-Result FAIL "Android package $packageId" "Missing. Use scripts/setup.ps1 -InstallMissingAndroidPackages after separately accepting licenses."
        }
    }

    $platformTools = Get-AndroidPackagePath -SdkRoot $root -PackageId ([string]$script:Manifest.android.deploymentPackage)
    if ($Deployment) {
        if (Test-Path -LiteralPath $platformTools -PathType Container) {
            Add-Result PASS 'Android platform-tools' $platformTools
        } else {
            Add-Result FAIL 'Android platform-tools' 'Required because -Deployment was requested.'
        }
    } else {
        Add-Result SKIP 'Android platform-tools' 'Required only when deployment is requested.'
    }

    $commandLineTools = Get-AndroidPackagePath -SdkRoot $root -PackageId ([string]$script:Manifest.android.provisioningPackage)
    if (Test-Path -LiteralPath $commandLineTools -PathType Container) {
        Add-Result PASS 'Android command-line tools' 'Available for optional provisioning.'
    } else {
        Add-Result SKIP 'Android command-line tools' 'Optional unless SDK provisioning is requested.'
    }
    return $root
}

function Test-LocalSdkConfiguration {
    param(
        [pscustomobject]$Flutter,
        [string]$AndroidRoot
    )
    $localProperties = Join-Path $script:RepositoryRoot 'android\local.properties'
    if (-not (Test-Path -LiteralPath $localProperties -PathType Leaf)) {
        Add-Result FAIL 'Machine-local Android configuration' "Missing $localProperties. Run scripts/setup.ps1 -ConfigureLocalProperties after reviewing -WhatIf."
        return
    }
    $configuredFlutter = Get-LocalProperty -Path $localProperties -Name 'flutter.sdk'
    $configuredAndroid = Get-LocalProperty -Path $localProperties -Name 'sdk.dir'
    if ($null -eq $Flutter) {
        Add-Result FAIL 'local.properties Flutter SDK' 'Cannot compare because the effective Flutter SDK did not resolve.'
    } elseif ([string]::IsNullOrWhiteSpace($configuredFlutter)) {
        Add-Result FAIL 'local.properties Flutter SDK' 'flutter.sdk is missing.'
    } elseif ([System.IO.Path]::GetFullPath($configuredFlutter).TrimEnd('\') -eq $Flutter.Root.TrimEnd('\')) {
        Add-Result PASS 'local.properties Flutter SDK' 'Matches the effective pinned Flutter SDK.'
    } else {
        Add-Result FAIL 'local.properties Flutter SDK' "Configured '$configuredFlutter' does not match effective '$($Flutter.Root)'."
    }
    if ([string]::IsNullOrWhiteSpace($AndroidRoot)) {
        Add-Result FAIL 'local.properties Android SDK' 'Cannot compare because the effective Android SDK did not resolve.'
    } elseif ([string]::IsNullOrWhiteSpace($configuredAndroid)) {
        Add-Result FAIL 'local.properties Android SDK' 'sdk.dir is missing.'
    } elseif ([System.IO.Path]::GetFullPath($configuredAndroid).TrimEnd('\') -eq $AndroidRoot.TrimEnd('\')) {
        Add-Result PASS 'local.properties Android SDK' 'Matches the effective Android SDK.'
    } else {
        Add-Result FAIL 'local.properties Android SDK' "Configured '$configuredAndroid' does not match effective '$AndroidRoot'."
    }
}

function Test-Node {
    param([bool]$Required)
    $node = if (-not [string]::IsNullOrWhiteSpace($NodePath)) {
        Resolve-ExplicitFile -Path $NodePath
    } else { Get-CommandPath -Name 'node.exe' }
    if ($null -eq $node) { $node = Get-CommandPath -Name 'node' }

    if (-not $Required) {
        if ([string]::IsNullOrWhiteSpace($node) -or -not (Test-Path -LiteralPath $node -PathType Leaf)) {
            Add-Result SKIP 'Node.js' 'Not required for an ordinary Release environment check.'
            return $null
        }
    }
    if ([string]::IsNullOrWhiteSpace($node) -or -not (Test-Path -LiteralPath $node -PathType Leaf)) {
        Add-Result FAIL 'Node.js' "Required for Quran research staging; install official Node $($script:Manifest.externalTools.node.supportedMajor).x or pass -NodePath."
        return $null
    }
    $result = Invoke-CapturedNative -Executable $node -Arguments @('--version')
    $versionText = ($result.Output -join '').Trim().TrimStart('v')
    if ($result.ExitCode -ne 0 -or $versionText -notmatch '^([0-9]+)\.') {
        if ($Required) { Add-Result FAIL 'Node.js' "Could not read a version from $node" }
        else { Add-Result WARN 'Node.js' "Optional executable could not be queried: $node" }
        return $null
    }
    $major = [int]$Matches[1]
    if ($major -ne [int]$script:Manifest.externalTools.node.supportedMajor) {
        if ($Required) {
            Add-Result FAIL 'Node.js' "Supported range is Node $($script:Manifest.externalTools.node.supportedMajor).x; found $versionText at $node."
        } else {
            Add-Result WARN 'Node.js' "Found optional Node $versionText; research staging supports $($script:Manifest.externalTools.node.supportedMajor).x."
        }
        return $node
    }
    Add-Result PASS 'Node.js' "$versionText at $node (reference $($script:Manifest.externalTools.node.referenceVersion))"
    Add-Result SKIP 'npm' 'Not required by MAAB build or Quran verification tooling.'
    return $node
}

function Test-GitAndLock {
    $git = if (-not [string]::IsNullOrWhiteSpace($GitPath)) {
        Resolve-ExplicitFile -Path $GitPath
    } else { Get-CommandPath -Name 'git.exe' }
    if ($null -eq $git) { $git = Get-CommandPath -Name 'git' }
    if ([string]::IsNullOrWhiteSpace($git) -or -not (Test-Path -LiteralPath $git -PathType Leaf)) {
        Add-Result FAIL 'Git' 'Git is required to validate the repository and committed dependency lock.'
        return $null
    }
    $versionResult = Invoke-CapturedNative -Executable $git -Arguments @('--version')
    if ($versionResult.ExitCode -eq 0) {
        Add-Result PASS 'Git' "$(($versionResult.Output -join ' ').Trim()) (reference version is not an exact requirement)"
    } else {
        Add-Result FAIL 'Git' "Version query failed for $git"
        return $null
    }

    $lockPath = Join-Path $script:RepositoryRoot ([string]$script:Manifest.dependencies.lockFile)
    if (-not (Test-Path -LiteralPath $lockPath -PathType Leaf)) {
        Add-Result FAIL 'Dependency lock' "Missing $lockPath"
        return $git
    }
    Add-Result PASS 'Dependency lock presence' $lockPath
    $status = @(& $git -C $script:RepositoryRoot status --porcelain -- ([string]$script:Manifest.dependencies.lockFile) 2>&1)
    if ($LASTEXITCODE -ne 0) {
        Add-Result FAIL 'Dependency lock Git consistency' ($status -join ' ')
    } elseif ($status.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace(($status -join ''))) {
        Add-Result FAIL 'Dependency lock Git consistency' 'pubspec.lock differs from the committed baseline. Owner approval is required before dependency restoration or build validation.'
    } else {
        Add-Result PASS 'Dependency lock Git consistency' 'pubspec.lock matches the committed baseline.'
    }
    return $git
}

function Test-LocalDependencies {
    foreach ($relativePath in @($script:Manifest.dependencies.localPathDependencies)) {
        $fullPath = Join-Path $script:RepositoryRoot ([string]$relativePath).Replace('/', '\')
        $pubspec = Join-Path $fullPath 'pubspec.yaml'
        if ((Test-Path -LiteralPath $fullPath -PathType Container) -and
            (Test-Path -LiteralPath $pubspec -PathType Leaf)) {
            Add-Result PASS "Local dependency $relativePath" $pubspec
        } else {
            Add-Result FAIL "Local dependency $relativePath" "Expected a tracked package with pubspec.yaml at $fullPath"
        }
    }
}

function Test-Adb {
    param([string]$AndroidRoot)
    if (-not $Deployment) {
        Add-Result SKIP 'ADB executable' 'Checked only when -Deployment is requested.'
        return
    }
    $adb = if (-not [string]::IsNullOrWhiteSpace($AdbPath)) {
        Resolve-ExplicitFile -Path $AdbPath
    } elseif (-not [string]::IsNullOrWhiteSpace($AndroidRoot)) {
        Join-Path $AndroidRoot 'platform-tools\adb.exe'
    } else { Get-CommandPath -Name 'adb.exe' }
    if ([string]::IsNullOrWhiteSpace($adb) -or -not (Test-Path -LiteralPath $adb -PathType Leaf)) {
        Add-Result FAIL 'ADB executable' 'Deployment was requested, but adb.exe was not found.'
        return
    }
    $result = Invoke-CapturedNative -Executable $adb -Arguments @('version')
    if ($result.ExitCode -eq 0) {
        Add-Result PASS 'ADB executable' "Available at $adb; exact reference version is not required."
    } else {
        Add-Result FAIL 'ADB executable' "Version query failed at $adb"
    }
}

function Test-ResourcePaths {
    param(
        [string[]]$RelativePaths,
        [Parameter(Mandatory = $true)][string]$GroupName
    )
    $missing = @()
    foreach ($relative in $RelativePaths) {
        $fullPath = Join-Path $script:RepositoryRoot $relative.Replace('/', '\')
        if (-not (Test-Path -LiteralPath $fullPath)) { $missing += $relative }
    }
    if ($missing.Count -eq 0) {
        Add-Result PASS $GroupName "All $($RelativePaths.Count) required paths exist (existence only; content integrity was not claimed)."
        return $true
    }
    Add-Result FAIL $GroupName "Missing: $($missing -join ', ')"
    return $false
}

function Test-QuranResources {
    param(
        [bool]$ResearchEnabled,
        [bool]$ReflowRequired,
        [string]$NodeExecutable,
        [pscustomobject]$Flutter
    )
    if (-not $ResearchEnabled) {
        Add-Result SKIP 'Base Quran research resources' 'Ordinary Release does not stage excluded research resources.'
        Add-Result SKIP 'QPC V4 Tajweed pack' 'Intentionally not required for ordinary Release.'
        Add-Result SKIP 'QPC V4 reflow bundle' 'Ordinary Release does not stage research resources.'
        return
    }

    $packRelative = [string]$script:Manifest.quranResources.tajweedPack.directory
    $packPath = Join-Path $script:RepositoryRoot $packRelative.Replace('/', '\')
    if (-not (Test-Path -LiteralPath $packPath -PathType Container)) {
        Add-Result FAIL 'QPC V4 Tajweed pack' "Missing $packRelative. It is intentionally absent from a fresh clone. Follow $($script:Manifest.quranResources.tajweedPack.documentation); do not add it to Git/LFS or bypass verification."
    } else {
        $pageCount = @(Get-ChildItem -LiteralPath (Join-Path $packPath 'pages') -Filter '*.png' -File -ErrorAction SilentlyContinue).Count
        $geometryCount = @(Get-ChildItem -LiteralPath (Join-Path $packPath 'geometry') -Filter '*.json.gz' -File -ErrorAction SilentlyContinue).Count
        if ($pageCount -eq 604 -and $geometryCount -eq 604) {
            Add-Result PASS 'QPC V4 Tajweed pack' 'Directory contains 604 PNGs and 604 geometry files (presence/count only; use -DeepIntegrity for the existing auditor).'
        } else {
            Add-Result FAIL 'QPC V4 Tajweed pack' "Expected 604 PNGs and 604 geometry files; found $pageCount and $geometryCount."
        }
    }

    $basePresent = Test-ResourcePaths -RelativePaths @($script:Manifest.quranResources.baseResearchPaths) -GroupName 'Base Quran research path set'
    if (-not $DeepIntegrity) {
        Add-Result SKIP 'Base Quran deep integrity' 'Not requested. Presence checks are not full integrity verification.'
    } elseif ($basePresent -and $null -ne $NodeExecutable -and $null -ne $Flutter) {
        $auditor = Join-Path $script:RepositoryRoot ([string]$script:Manifest.quranResources.tajweedPack.auditor).Replace('/', '\')
        $inventory = Join-Path $script:RepositoryRoot ([string]$script:Manifest.quranResources.tajweedPack.trackedInventory).Replace('/', '\')
        $audit = Invoke-CapturedNative -Executable $NodeExecutable -Arguments @($auditor, 'verify', '--pack', $packPath, '--inventory', $inventory)
        if ($audit.ExitCode -eq 0) {
            Add-Result PASS 'QPC V4 Tajweed integrity' (($audit.Output | Select-Object -First 1) -join ' ')
        } else {
            Add-Result FAIL 'QPC V4 Tajweed integrity' ($audit.Output -join ' ')
        }

        $coreManifestPath = Join-Path $script:RepositoryRoot 'quran_resources\qpc_research_core\quran_core_manifest.json'
        $coreDatabasePath = Join-Path $script:RepositoryRoot 'quran_resources\qpc_research_core\quran_core.db'
        try {
            $coreManifest = Get-Content -Raw -LiteralPath $coreManifestPath | ConvertFrom-Json
            $coreHash = (Get-FileHash -LiteralPath $coreDatabasePath -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($coreHash -eq [string]$coreManifest.database_sha256) {
                Add-Result PASS 'Quran Core checksum' $coreHash
            } else {
                Add-Result FAIL 'Quran Core checksum' "Expected $($coreManifest.database_sha256); found $coreHash"
            }
        } catch { Add-Result FAIL 'Quran Core checksum' $_.Exception.Message }

        $dart = $Flutter.DartExecutable
        $tanzil = Join-Path $script:RepositoryRoot 'tool\quran\tanzil\build_tanzil_copy_text.dart'
        $tanzilAudit = Invoke-CapturedNative -Executable $dart -Arguments @(
            'run', $tanzil, 'verify',
            '--source', (Join-Path $script:RepositoryRoot 'quran_resources\tanzil_simple_1_1_copy\quran-simple.xml'),
            '--core', $coreDatabasePath,
            '--artifact', (Join-Path $script:RepositoryRoot 'quran_resources\tanzil_simple_1_1_copy\tanzil_simple_1_1_copy_text.json'),
            '--manifest', (Join-Path $script:RepositoryRoot 'quran_resources\tanzil_simple_1_1_copy\tanzil_simple_1_1_copy_text_manifest.json')
        )
        if ($tanzilAudit.ExitCode -eq 0) { Add-Result PASS 'Tanzil deep integrity' (($tanzilAudit.Output | Select-Object -First 1) -join ' ') }
        else { Add-Result FAIL 'Tanzil deep integrity' ($tanzilAudit.Output -join ' ') }

        $muyassar = Join-Path $script:RepositoryRoot 'tool\quran\quranenc\build_quranenc_muyassar.dart'
        $muyassarAudit = Invoke-CapturedNative -Executable $dart -Arguments @(
            'run', $muyassar, 'verify',
            '--source', (Join-Path $script:RepositoryRoot 'quran_resources\quranenc_arabic_moyassar\source\arabic_moyassar.sqlite'),
            '--list-all', (Join-Path $script:RepositoryRoot 'quran_resources\quranenc_arabic_moyassar\source\translations_list_all.json'),
            '--list-ar', (Join-Path $script:RepositoryRoot 'quran_resources\quranenc_arabic_moyassar\source\translations_list_ar.json'),
            '--core', $coreDatabasePath,
            '--artifact', (Join-Path $script:RepositoryRoot 'quran_resources\quranenc_arabic_moyassar\quranenc_arabic_moyassar_tafsir.json'),
            '--manifest', (Join-Path $script:RepositoryRoot 'quran_resources\quranenc_arabic_moyassar\quranenc_arabic_moyassar_manifest.json')
        )
        if ($muyassarAudit.ExitCode -eq 0) { Add-Result PASS 'QuranEnc Al-Muyassar deep integrity' (($muyassarAudit.Output | Select-Object -First 1) -join ' ') }
        else { Add-Result FAIL 'QuranEnc Al-Muyassar deep integrity' ($muyassarAudit.Output -join ' ') }
    } else {
        Add-Result FAIL 'Base Quran deep integrity' 'Cannot run because required resources, Node.js, or the pinned Dart SDK are unavailable.'
    }

    foreach ($gap in @($script:Manifest.quranResources.integrityCoverageGaps)) {
        Add-Result WARN 'Documented Quran integrity coverage gap' ([string]$gap)
    }

    if (-not $ReflowRequired) {
        Add-Result SKIP 'QPC V4 reflow bundle' 'Selected target does not require standalone reflow staging.'
        return
    }
    $reflowPresent = Test-ResourcePaths -RelativePaths @($script:Manifest.quranResources.reflowPaths) -GroupName 'QPC V4 reflow path set'
    if (-not $DeepIntegrity) {
        Add-Result SKIP 'QPC V4 reflow deep integrity' 'Not requested; only required-path existence was checked.'
    } elseif ($reflowPresent -and $null -ne $NodeExecutable) {
        $verifier = Join-Path $script:RepositoryRoot 'tool\quran\qpc_v4\build_qpc_v4_reflow_bundle.js'
        $audit = Invoke-CapturedNative -Executable $NodeExecutable -Arguments @($verifier, 'verify')
        if ($audit.ExitCode -eq 0) { Add-Result PASS 'QPC V4 reflow deep integrity' (($audit.Output | Select-Object -First 1) -join ' ') }
        else { Add-Result FAIL 'QPC V4 reflow deep integrity' ($audit.Output -join ' ') }
    } else {
        Add-Result FAIL 'QPC V4 reflow deep integrity' 'Cannot run because paths or Node.js are unavailable.'
    }
}

try {
    try { $script:Manifest = Get-Content -Raw -LiteralPath $script:ManifestPath | ConvertFrom-Json }
    catch { throw "Cannot load ${script:ManifestPath}: $($_.Exception.Message)" }
    if ([string]$script:Manifest.schemaVersion -ne '1.1') {
        throw "Unsupported environment manifest schema: $($script:Manifest.schemaVersion)"
    }

    $normalizedTarget = $Target.Replace('\', '/').TrimStart('./')
    $researchEnabled = @($script:Manifest.quranResources.researchStagingModes) -contains $Mode
    $reflowRequired = $researchEnabled -and (@($script:Manifest.quranResources.standaloneResearchTargets) -contains $normalizedTarget)

    Write-Host "MAAB environment doctor"
    Write-Host "Repository: $script:RepositoryRoot"
    Write-Host "Mode: $Mode"
    Write-Host "Target: $normalizedTarget"
    Write-Host "Deep integrity: $([bool]$DeepIntegrity)"

    $flutter = Test-Flutter
    Test-FvmConfiguration
    $effectiveJava = Test-Java -Flutter $flutter
    Test-GradleConfiguration -Flutter $flutter
    $androidRoot = Test-AndroidSdk
    Test-LocalSdkConfiguration -Flutter $flutter -AndroidRoot $androidRoot
    $node = Test-Node -Required:$researchEnabled
    $git = Test-GitAndLock
    Test-LocalDependencies
    Test-Adb -AndroidRoot $androidRoot
    Test-QuranResources -ResearchEnabled:$researchEnabled -ReflowRequired:$reflowRequired -NodeExecutable $node -Flutter $flutter

    Write-Host ('Summary: PASS={0} WARN={1} FAIL={2} SKIP={3}' -f `
        @($script:Results | Where-Object Status -eq 'PASS').Count,
        @($script:Results | Where-Object Status -eq 'WARN').Count,
        @($script:Results | Where-Object Status -eq 'FAIL').Count,
        @($script:Results | Where-Object Status -eq 'SKIP').Count)
    if ($script:FailCount -gt 0) {
        Write-Host 'Environment check failed. No build was executed.'
        exit 1
    }
    Write-Host 'Environment check passed. This does not claim that an application build was executed.'
    exit 0
}
catch {
    Add-Result FAIL 'Doctor execution' $_.Exception.Message
    Write-Host 'Environment check failed. No build was executed.'
    exit 1
}
