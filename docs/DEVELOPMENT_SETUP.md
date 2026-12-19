# MAAB development environment

MAAB uses the original developer's working environment as the authoritative
Windows baseline. New developer machines must match MAAB; project configuration
must not be changed to accommodate a different local toolchain.

The environment scripts are additive. They do not upgrade Flutter, change the
global `PATH`, install software without approval, accept licenses automatically,
or provision restricted Quran resources.

> Start from an owner-approved canonical commit. A clone of an older remote
> branch is not an acceptable substitute, even if its environment doctor passes.

## Authoritative versions

Exact pins:

| Component | Required value |
|---|---|
| Flutter | 3.47.6 stable |
| Flutter framework revision | `5fc346839b5d0eef006ed8404392afb4dfae428d` |
| Flutter engine revision | `692136cb6582dbfc5af3fb33c2515a069f2f66d0` |
| Dart | 3.13.5 |
| Gradle wrapper | 8.14, `all` distribution |
| Android Gradle Plugin | 8.11.1 |
| Kotlin Gradle Plugin | 2.2.20 |
| Flutter plugin loader | 1.0.0 |
| Flutter-selected build JDK | Java 21 (reference JBR 21.0.6) |
| Java source/target and Kotlin JVM target | 17 |
| compileSdk / targetSdk / minSdk | 36 / 36 / 24 |
| Android Build Tools | 35.0.0 |
| Android NDK | 28.2.13676358 |
| CMake | 3.22.1 |

Required Android package IDs:

```text
platforms;android-36
build-tools;35.0.0
ndk;28.2.13676358
cmake;3.22.1
```

Java policy: the JDK actually selected by the resolved Flutter executable must
be Java major 21. Android Studio JBR 21.0.6 is the reference runtime. Another
Java 21 patch is allowed with a warning; Java 17 and Java 25 are rejected as
build runtimes. The original terminal may continue to use Temurin 17.0.16+8,
because terminal Java is not the Flutter build authority. Java/Kotlin source and
bytecode targets remain 17.

Setup and doctor establish the effective build JDK from the exact resolved
Flutter executable's verbose doctor evidence. They also check project/user
`org.gradle.java.home` and Gradle daemon-JVM criteria for conflicting overrides.
`-JdkPath` is an assertion: it must match Flutter's actual selection and never
changes persistent Flutter configuration.

Reference, not exact, versions are Git 2.50.0.windows.1, ADB 35.0.2, and Android
command-line tools 19.0. Git is required, but its reference version is not an
exact pin. ADB is required only for deployment. Command-line tools are required
only when provisioning SDK packages.

Node 22.x is required for debug/profile/private-QA Quran verification; the
reference version is 22.17.1. npm is not required. FVM is optional.

The machine-independent source of truth is
`scripts/environment.lock.json`. It intentionally contains no absolute paths
and refers to the existing Quran integrity manifests rather than duplicating
their checksums.

## Existing Flutter SDK (recommended)

Download Flutter only from the official Flutter distribution if it is not
already installed. Extract it to a user-writable directory. Do not run
`flutter upgrade`.

From any directory, preview setup with explicit paths:

```powershell
& '<repo>\scripts\setup.ps1' `
  -FlutterSdkPath 'C:\path\to\flutter' `
  -AndroidSdkPath 'D:\path\to\Android\Sdk' `
  -WhatIf
```

The script validates actual SDK Git `HEAD`, requires a clean tracked SDK state,
and compares that checkout with the cached framework/engine metadata and the
`3.47.6` / Dart 3.13.5 pins. Matching cache metadata can never hide a wrong or
unverifiable checkout revision. Paths containing spaces are supported.

After reviewing the dry run, approve only the ignored local-properties update:

```powershell
& '<repo>\scripts\setup.ps1' `
  -FlutterSdkPath 'C:\path\to\flutter' `
  -AndroidSdkPath 'D:\path\to\Android\Sdk' `
  -ConfigureLocalProperties
```

Pass `-JdkPath 'C:\path\to\jdk'` to assert which JDK Flutter must already select.
A mismatch is blocking. The script never runs `flutter config --jdk-dir` and
does not persist a JDK choice locally or globally.

## Optional FVM flow

FVM is not required and is not installed by the setup script. If a developer
chooses FVM, install it separately, then run:

```powershell
fvm install 3.47.6
& .\scripts\setup.ps1 -UseFvm -AndroidSdkPath 'D:\path\to\Android\Sdk' -WhatIf
& .\scripts\doctor.ps1 -UseFvm -Mode Debug
```

`.fvmrc` selects version 3.47.6, while setup and doctor separately validate the
FVM checkout's actual Git `HEAD`, tracked state, cached framework/engine
revisions, Dart version, and effective Flutter-selected JDK.

### FVM kernel binary errors

Errors such as an invalid/missing kernel binary usually mean FVM's cached SDK
or its Dart snapshot is incomplete, or an old FVM launcher is being resolved.

1. Run `Get-Command fvm -All` and confirm which executable is selected.
2. Run `fvm list` and verify 3.47.6 is installed.
3. Remove/reinstall only the affected FVM-managed SDK through FVM after explicit
   approval; do not delete the global Flutter or Pub caches as a workaround.
4. Bypass FVM safely by supplying `-FlutterSdkPath` to the MAAB scripts.

Never change MAAB's Flutter pin to make a broken FVM cache appear compatible.

## Android SDK provisioning

Inspect first:

```powershell
.\scripts\setup.ps1 -WhatIf
```

License acceptance is deliberately a separate explicit action:

```powershell
.\scripts\setup.ps1 -AcceptAndroidLicenses
```

Then install only missing locked packages through the official `sdkmanager`:

```powershell
.\scripts\setup.ps1 -InstallMissingAndroidPackages
```

Both actions prompt for confirmation and are never performed by `-WhatIf`.
Use `-IncludeDeploymentTools` to include `platform-tools` when preparing a
device-development machine. The script never installs unrelated platforms,
Build Tools, NDKs, system images, or emulators.

## Environment doctor

The default doctor is non-destructive and does not build the application:

```powershell
.\scripts\doctor.ps1 -Mode Debug
.\scripts\doctor.ps1 -Mode Profile
.\scripts\doctor.ps1 -Mode Release
.\scripts\doctor.ps1 -Mode PrivateQuranQA
```

Check a standalone research target with its exact repository-relative path:

```powershell
.\scripts\doctor.ps1 -Mode Debug `
  -Target 'tool/quran/qpc_v4/reflow_proof_main.dart'
```

Validate ADB/platform-tools only when deployment is intended:

```powershell
.\scripts\doctor.ps1 -Mode Debug -Deployment
```

`PASS`, `WARN`, `FAIL`, and `SKIP` have distinct meanings. The exit code is zero
only when there are no blocking failures. Optional tools do not create blocking
failures. A successful doctor result means the selected environment and resource
presence checks passed; it does **not** mean an APK/AAB or application run passed.
Only a real, separately approved build can establish build success.

`-DeepIntegrity` explicitly opts into existing Quran verifiers, including Dart
tool execution that may update local tool state. It still does not build:

```powershell
.\scripts\doctor.ps1 -Mode Debug -DeepIntegrity
```

## Variant-specific Quran resources

| Mode | Base research resources | Reflow bundle for listed standalone targets |
|---|---:|---:|
| Debug | Required | Required |
| Profile | Required | Required |
| PrivateQuranQA | Required | Required |
| ordinary Release | Excluded | Excluded |

The mandatory local Tajweed pack for research-enabled variants is:

```text
quran_resources/qpc_v4_tajweed_pack/
```

It is intentionally ignored and absent from a fresh clone. Its tracked inventory
and existing auditor are:

```text
quran_resources/qpc_v4_tajweed_pack_integrity.json
tool/quran/qpc_v4/audit_qpc_v4_pack_integrity.js
```

Do not add the pack to Git or Git LFS. Do not bypass its auditor. Do not copy or
publish it without explicit authorization. Follow
`tool/quran/qpc_v4/README.md` for the authorized manual generation mechanism.
When generation has been approved, the documented command is:

```powershell
node tool\quran\qpc_v4\build_qpc_v4_tajweed_pack.js --layout phone-native
```

Then verify it without changing its content:

```powershell
node tool\quran\qpc_v4\audit_qpc_v4_pack_integrity.js verify `
  --pack quran_resources\qpc_v4_tajweed_pack `
  --inventory quran_resources\qpc_v4_tajweed_pack_integrity.json
```

The setup script never performs this generation. Existing research-only and
release restrictions remain authoritative.

Known coverage gaps are documented, not changed by Environment Lock v1.1:
As-Siraj and the two comparison fonts are staged without Gradle integrity tasks.

## Dependency restoration policy

The project owner must approve the canonical committed `pubspec.lock`. The setup
script refuses restoration whenever that file is dirty or staged differently
from the current commit.

After canonical handoff, explicitly request locked restoration:

```powershell
.\scripts\setup.ps1 -RestoreDependencies
```

This runs `flutter pub get --enforce-lockfile`, never `flutter pub upgrade`, and
verifies that `pubspec.lock` did not change. Do not use this command while the
owner's current lockfile decision remains unresolved.

## Devices and emulators

For a physical device, install `platform-tools`, enable developer options/USB
debugging, and run the doctor with `-Deployment`. For an emulator, install an
owner-approved emulator and system image separately through official Android
tools. Emulator/system-image versions are not build requirements and are not
installed by MAAB setup.

## Windows troubleshooting

### Wrong Flutter or Dart is selected

```powershell
Get-Command flutter -All
Get-Command dart -All
.\scripts\doctor.ps1 -FlutterSdkPath 'C:\exact\flutter' -Mode Release
```

Prefer explicit script parameters. Do not replace global PATH or run
`flutter upgrade`.

### Flutter revision mismatch

The `3.47.6` label alone is insufficient. Install the official SDK that reports
framework revision `5fc346839b5d0eef006ed8404392afb4dfae428d` and engine revision
`692136cb6582dbfc5af3fb33c2515a069f2f66d0`. Point the scripts at it explicitly.
Do not edit the manifest to match another SDK.

### Java resolution

```powershell
Get-Command java -All
$env:JAVA_HOME
.\scripts\doctor.ps1 -JdkPath 'C:\path with spaces\jdk' -Mode Release
```

Terminal Java 17 is not a failure when Flutter correctly selects approved JBR
21. `-JdkPath` does not select Java; it asserts agreement with Flutter. If the
wrong JDK is selected, review `flutter doctor -v`, Flutter's existing `jdk-dir`
configuration, the Android Studio installation Flutter detects,
`org.gradle.java.home`, and Gradle daemon-JVM criteria. Persistent Flutter
configuration changes require separate explicit owner approval. The Java/Kotlin
compilation targets remain 17.

### Missing Android packages

Run doctor to obtain exact missing package IDs. Accept licenses separately, then
run the explicit installation action shown above. Do not install every SDK
version merely because it is available.

### Missing Quran resources

Ordinary Release must report research resources as `SKIP`. Debug, Profile, and
PrivateQuranQA must fail if the ignored Tajweed pack is missing. Obtain owner
authorization and follow the existing QPC README; never disable verification.

### Gradle memory

MAAB's existing Gradle settings request an 8 GB heap, 4 GB maximum metaspace,
and a 512 MB code cache. On a constrained machine, close memory-heavy programs,
ensure the Windows page file is enabled, stop unused emulators, and retry one
build at a time. Do not lower the committed Gradle memory settings as a local
environment workaround. Any future change requires owner review and a separate
task.
