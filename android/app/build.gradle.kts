import groovy.json.JsonSlurper
import java.nio.charset.StandardCharsets
import java.security.MessageDigest
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val dartDefines = providers.gradleProperty("dart-defines").orNull
    .orEmpty()
    .split(',')
    .mapNotNull { encoded ->
        runCatching {
            String(Base64.getDecoder().decode(encoded), StandardCharsets.UTF_8)
        }.getOrNull()
    }
    .filter { it.contains('=') }
    .associate { define -> define.substringBefore('=') to define.substringAfter('=') }
val privateQuranQaBuild =
    dartDefines["MAAB_PRIVATE_QURAN_QA"]?.equals("true", ignoreCase = true) == true
if (privateQuranQaBuild) {
    logger.lifecycle(
        "MAAB private Quran QA release gate enabled; research metadata remains unchanged.",
    )
}

android {
    namespace = "com.mahmoudelnahrawy.tasbeh"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.mahmoudelnahrawy.tasbeh"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["maabMainActivity"] = ".MainActivity"
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
            if (privateQuranQaBuild) {
                applicationIdSuffix = ".quranqa"
                versionNameSuffix = "-private-quran-qa"
            }
        }
    }

    if (privateQuranQaBuild) {
        // Flutter's target-platform flag limits its own runtime artifacts,
        // but transitive AARs may still package JNI libraries for other ABIs.
        packaging {
            jniLibs.excludes += setOf(
                "lib/armeabi/**",
                "lib/armeabi-v7a/**",
                "lib/x86/**",
                "lib/x86_64/**",
            )
        }
    }
}

flutter {
    source = "../.."
}

// ARM64 debug-only JNI. Model files stay in app-private storage, outside the APK.
val tasmeeRoot = rootProject.projectDir.parentFile
val tasmeeSdkProperties = Properties().apply {
    rootProject.file("local.properties").inputStream().use(::load)
}
val tasmeeSdk = File(tasmeeSdkProperties.getProperty("sdk.dir"))
val tasmeeCmake = File(tasmeeSdk, "cmake/3.22.1/bin/cmake.exe")
val tasmeeNinja = File(tasmeeSdk, "cmake/3.22.1/bin/ninja.exe")
val tasmeeNativeBuild = layout.buildDirectory.dir("tasmee-native").get().asFile
val tasmeeJni = layout.buildDirectory.dir("tasmee-jni/arm64-v8a").get().asFile
val tasmeeSherpa = File(tasmeeRoot, ".codex-attachments/tasmee/sherpa-onnx-2.0.4.aar")
dependencies { add("debugImplementation", files(tasmeeSherpa)) }
val verifyDebugTasmeeRuntime by tasks.registering {
    doLast {
        check(tasmeeSherpa.isFile) { "Run python tool/tasmee/prepare_nvidia.py first" }
        val digest = MessageDigest.getInstance("SHA-256")
        tasmeeSherpa.inputStream().use { input ->
            val buffer = ByteArray(65536)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                digest.update(buffer, 0, count)
            }
        }
        check(digest.digest().joinToString("") { "%02x".format(it) } ==
            "1a0408dd0b315e20c2f7a340476c56e5581e923f44e0dc38e9f7750640905efc") {
            "sherpa-onnx runtime checksum mismatch"
        }
    }
}
android.sourceSets.getByName("debug").jniLibs.srcDir(tasmeeJni.parentFile)
val configureDebugTasmee by tasks.registering(Exec::class) {
    commandLine(tasmeeCmake, "-S", file("src/debug/cpp"), "-B", tasmeeNativeBuild,
        "-G", "Ninja", "-DCMAKE_MAKE_PROGRAM=${tasmeeNinja.absolutePath}",
        "-DCMAKE_TOOLCHAIN_FILE=${File(tasmeeSdk, "ndk/28.2.13676358/build/cmake/android.toolchain.cmake")}",
        "-DANDROID_ABI=arm64-v8a", "-DANDROID_PLATFORM=android-24", "-DANDROID_STL=c++_static",
        "-DCMAKE_BUILD_TYPE=Release", "-DWHISPER_SOURCE=${File(tasmeeRoot, ".codex-attachments/tasmee/whisper.cpp")}")
}
val buildDebugTasmeeNative by tasks.registering(Exec::class) {
    dependsOn(configureDebugTasmee)
    commandLine(tasmeeCmake, "--build", tasmeeNativeBuild, "--target", "maab_tasmee", "-j", "4")
    doLast {
        copy { from(File(tasmeeNativeBuild, "libmaab_tasmee.so")); into(tasmeeJni) }
    }
}
tasks.matching { it.name == "preDebugBuild" }.configureEach { dependsOn(buildDebugTasmeeNative, verifyDebugTasmeeRuntime) }

// Research Mushaf resources are staged only into Android debug/profile assets.
// Release variants never receive these local, non-approved resources.
val repositoryRoot = rootProject.projectDir.parentFile
val localProperties = Properties().apply {
    rootProject.file("local.properties").inputStream().use(::load)
}
val dartExecutable = File(
    localProperties.getProperty("flutter.sdk")
        ?: throw GradleException("flutter.sdk is missing from android/local.properties"),
    "bin/dart.bat",
)
val quranResourcesRoot = repositoryRoot.resolve("quran_resources")
val qpcPackRoot = quranResourcesRoot.resolve("qpc_v4_tajweed_pack")
val qpcPackInventory = quranResourcesRoot.resolve("qpc_v4_tajweed_pack_integrity.json")
val qpcPackAuditor = repositoryRoot.resolve("tool/quran/qpc_v4/audit_qpc_v4_pack_integrity.js")
val quranCoreRoot = quranResourcesRoot.resolve("qpc_research_core")
val quranCoreDatabase = quranCoreRoot.resolve("quran_core.db")
val quranCoreManifest = quranCoreRoot.resolve("quran_core_manifest.json")
val tanzilCopyRoot = quranResourcesRoot.resolve("tanzil_simple_1_1_copy")
val tanzilCopySource = tanzilCopyRoot.resolve("quran-simple.xml")
val tanzilCopyArtifact = tanzilCopyRoot.resolve("tanzil_simple_1_1_copy_text.json")
val tanzilCopyManifest = tanzilCopyRoot.resolve("tanzil_simple_1_1_copy_text_manifest.json")
val tanzilCopyVerifier = repositoryRoot.resolve("tool/quran/tanzil/build_tanzil_copy_text.dart")
val quranEncTafsirRoot = quranResourcesRoot.resolve("quranenc_arabic_moyassar")
val quranEncTafsirSource = quranEncTafsirRoot.resolve("source/arabic_moyassar.sqlite")
val quranEncTafsirListAll = quranEncTafsirRoot.resolve("source/translations_list_all.json")
val quranEncTafsirListArabic = quranEncTafsirRoot.resolve("source/translations_list_ar.json")
val quranEncTafsirArtifact = quranEncTafsirRoot.resolve("quranenc_arabic_moyassar_tafsir.json")
val quranEncTafsirManifest = quranEncTafsirRoot.resolve("quranenc_arabic_moyassar_manifest.json")
val quranEncTafsirVerifier = repositoryRoot.resolve("tool/quran/quranenc/build_quranenc_muyassar.dart")
val quranEncSerajRoot = quranResourcesRoot.resolve("quranenc_arabic_seraj")
val quranEncSerajDatabase = quranEncSerajRoot.resolve("source/arabic_seraj.sqlite")
val quranEncSerajManifest = quranEncSerajRoot.resolve("quranenc_arabic_seraj_manifest.json")
val qpcReflowRoot = quranResourcesRoot.resolve("qpc_v4_reflow")
val qpcReflowManifest = qpcReflowRoot.resolve("manifest.json")
val qpcReflowArtifact = qpcReflowRoot.resolve("qpc_v4_reflow_glyphs.json")
val qpcReflowVerifier = repositoryRoot.resolve("tool/quran/qpc_v4/build_qpc_v4_reflow_bundle.js")
val singleFontComparisonRoot = quranResourcesRoot.resolve("single_font_comparison/fonts")
val generatedQuranResearchAssets = layout.buildDirectory.dir("generated/quranResearchAssets/nonRelease")
val flutterTarget = providers.gradleProperty("target")
    .orElse("lib/main.dart")
    .get()
    .replace('\\', '/')
val qpcV4ReflowResearchTargets = setOf(
    "tool/quran/qpc_v4/reflow_proof_main.dart",
    "tool/quran/qpc_v4/reflow_tafsir_preview_main.dart",
    "tool/quran/quran_font_comparison_main.dart",
    "tool/quran/single_font_quran_proof_main.dart",
)
val stagesQpcV4ReflowResearchAssets = qpcV4ReflowResearchTargets.any { target ->
    flutterTarget == target || flutterTarget.endsWith("/$target")
}
val verifyQpcV4TajweedPackIntegrity by tasks.registering(Exec::class) {
    description = "Verifies the research-only QPC V4 Tajweed pack before debug/profile asset staging."
    workingDir(repositoryRoot)
    commandLine(
        "node",
        qpcPackAuditor.absolutePath,
        "verify",
        "--pack",
        qpcPackRoot.absolutePath,
        "--inventory",
        qpcPackInventory.absolutePath,
    )
    inputs.file(qpcPackAuditor)
    inputs.file(qpcPackInventory)
    inputs.file(qpcPackRoot.resolve("manifest.json"))
    inputs.dir(qpcPackRoot.resolve("pages"))
    inputs.dir(qpcPackRoot.resolve("geometry"))
}
val verifyResearchQuranCoreIntegrity by tasks.registering {
    description = "Verifies the research Quran Core before non-public Quran asset staging."
    inputs.file(quranCoreManifest)
    inputs.file(quranCoreDatabase)
    doLast {
        if (!quranCoreManifest.isFile) {
            throw GradleException("Research Quran Core manifest is missing: $quranCoreManifest")
        }
        val manifest = JsonSlurper().parse(quranCoreManifest) as? Map<*, *>
            ?: throw GradleException("Research Quran Core manifest must be a JSON object")
        if (manifest["artifact"] != quranCoreDatabase.name) {
            throw GradleException("Research Quran Core manifest names an unexpected artifact")
        }
        if (manifest["dataset_kind"] != "research") {
            throw GradleException("Research Quran Core manifest has an unexpected dataset kind")
        }
        if (manifest["schema_version"] != 2) {
            throw GradleException("Research Quran Core manifest has an unsupported schema version")
        }
        val expectedChecksum = manifest["database_sha256"] as? String
        if (expectedChecksum == null || !Regex("^[a-f0-9]{64}$").matches(expectedChecksum)) {
            throw GradleException("Research Quran Core manifest has an invalid database checksum")
        }
        if (!quranCoreDatabase.isFile) {
            throw GradleException("Research Quran Core database is missing: $quranCoreDatabase")
        }
        val digest = MessageDigest.getInstance("SHA-256")
        quranCoreDatabase.inputStream().use { input ->
            val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                digest.update(buffer, 0, count)
            }
        }
        val actualChecksum = digest.digest().joinToString("") { "%02x".format(it) }
        if (actualChecksum != expectedChecksum) {
            throw GradleException(
                "Research Quran Core database checksum mismatch " +
                    "(expected $expectedChecksum, found $actualChecksum)",
            )
        }
        logger.lifecycle("Research Quran Core integrity verified: $actualChecksum")
    }
}
val verifyTanzilCopyTextIntegrity by tasks.registering(Exec::class) {
    description = "Verifies all Tanzil Simple 1.1 copy-text Ayahs before debug/profile staging."
    workingDir(repositoryRoot)
    commandLine(
        dartExecutable.absolutePath,
        "run",
        tanzilCopyVerifier.absolutePath,
        "verify",
        "--source",
        tanzilCopySource.absolutePath,
        "--core",
        quranCoreDatabase.absolutePath,
        "--artifact",
        tanzilCopyArtifact.absolutePath,
        "--manifest",
        tanzilCopyManifest.absolutePath,
    )
    inputs.file(tanzilCopyVerifier)
    inputs.file(tanzilCopySource)
    inputs.file(tanzilCopyArtifact)
    inputs.file(tanzilCopyManifest)
    inputs.file(quranCoreDatabase)
}
val verifyQuranEncMuyassarIntegrity by tasks.registering(Exec::class) {
    description = "Verifies QuranEnc Al-Muyassar coverage and checksums before debug/profile staging."
    workingDir(repositoryRoot)
    commandLine(
        dartExecutable.absolutePath,
        "run",
        quranEncTafsirVerifier.absolutePath,
        "verify",
        "--source",
        quranEncTafsirSource.absolutePath,
        "--list-all",
        quranEncTafsirListAll.absolutePath,
        "--list-ar",
        quranEncTafsirListArabic.absolutePath,
        "--core",
        quranCoreDatabase.absolutePath,
        "--artifact",
        quranEncTafsirArtifact.absolutePath,
        "--manifest",
        quranEncTafsirManifest.absolutePath,
    )
    inputs.file(quranEncTafsirVerifier)
    inputs.file(quranEncTafsirSource)
    inputs.file(quranEncTafsirListAll)
    inputs.file(quranEncTafsirListArabic)
    inputs.file(quranCoreDatabase)
    inputs.file(quranEncTafsirArtifact)
    inputs.file(quranEncTafsirManifest)
}
val verifyQpcV4ReflowIntegrity by tasks.registering(Exec::class) {
    description = "Verifies the complete research QPC V4 reflow bundle for standalone research tooling."
    workingDir(repositoryRoot)
    commandLine("node", qpcReflowVerifier.absolutePath, "verify")
    inputs.file(qpcReflowVerifier)
    inputs.file(qpcReflowManifest)
    inputs.file(qpcReflowArtifact)
    inputs.dir(qpcReflowRoot.resolve("fonts"))
}
val prepareQuranResearchAssets by tasks.registering(Sync::class) {
    dependsOn(
        verifyQpcV4TajweedPackIntegrity,
        verifyResearchQuranCoreIntegrity,
        verifyTanzilCopyTextIntegrity,
        verifyQuranEncMuyassarIntegrity,
    )
    if (stagesQpcV4ReflowResearchAssets) {
        dependsOn(verifyQpcV4ReflowIntegrity)
        from(qpcReflowManifest) {
            into("flutter_assets/quran_research/qpc_v4_reflow")
        }
        from(qpcReflowArtifact) {
            into("flutter_assets/quran_research/qpc_v4_reflow")
        }
        from(qpcReflowRoot.resolve("LICENSE-NOTICE.md")) {
            into("flutter_assets/quran_research/qpc_v4_reflow")
        }
        from(qpcReflowRoot.resolve("fonts")) {
            into("flutter_assets/quran_research/qpc_v4_reflow/fonts")
        }
    }
    from(qpcPackRoot.resolve("manifest.json")) {
        into("flutter_assets/quran_research/qpc_v4_tajweed_pack")
    }
    from(qpcPackRoot.resolve("pages")) {
        into("flutter_assets/quran_research/qpc_v4_tajweed_pack/pages")
    }
    from(qpcPackRoot.resolve("geometry")) {
        into("flutter_assets/quran_research/qpc_v4_tajweed_pack/geometry")
        rename("(.+)\\.json\\.gz", "$1.json_gz")
    }
    from(qpcPackRoot.resolve("licenses")) {
        into("flutter_assets/quran_research/qpc_v4_tajweed_pack/licenses")
    }
    from(qpcPackRoot.resolve("README_RESEARCH_ONLY.md")) {
        into("flutter_assets/quran_research/qpc_v4_tajweed_pack")
    }
    from(quranCoreDatabase) {
        into("flutter_assets/quran_research/qpc_research_core")
    }
    from(quranCoreManifest) {
        into("flutter_assets/quran_research/qpc_research_core")
    }
    from(tanzilCopyArtifact) {
        into("flutter_assets/quran_research/tanzil_simple_1_1_copy")
    }
    from(tanzilCopyManifest) {
        into("flutter_assets/quran_research/tanzil_simple_1_1_copy")
    }
    from(quranEncTafsirArtifact) {
        into("flutter_assets/quran_research/quranenc_arabic_moyassar")
    }
    from(quranEncTafsirManifest) {
        into("flutter_assets/quran_research/quranenc_arabic_moyassar")
    }
    from(quranEncSerajDatabase) {
        into("flutter_assets/quran_research/quranenc_arabic_seraj")
    }
    from(quranEncSerajManifest) {
        into("flutter_assets/quran_research/quranenc_arabic_seraj")
    }
    from(singleFontComparisonRoot.resolve("uthmanic_hafs_v20.ttf")) {
        into("flutter_assets/quran_research/single_font_comparison/fonts")
    }
    from(singleFontComparisonRoot.resolve("AmiriQuran.ttf")) {
        into("flutter_assets/quran_research/single_font_comparison/fonts")
    }
    into(generatedQuranResearchAssets)
}

android.sourceSets.getByName("debug").assets.srcDir(generatedQuranResearchAssets)
android.sourceSets.maybeCreate("profile").assets.srcDir(generatedQuranResearchAssets)
if (privateQuranQaBuild) {
    android.sourceSets.getByName("release").assets.srcDir(generatedQuranResearchAssets)
}
tasks.configureEach {
    if (
        name == "mergeDebugAssets" ||
        name == "mergeProfileAssets" ||
        (privateQuranQaBuild && name == "mergeReleaseAssets")
    ) {
        dependsOn(prepareQuranResearchAssets)
    }
}
