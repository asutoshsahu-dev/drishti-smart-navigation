import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.smart_navigation"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "org.technocrat.drishti"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        var mapsApiKey = (project.findProperty("MAPS_API_KEY") as String? ?: "").trim()
        if (mapsApiKey.isEmpty()) {
            val envFile = rootProject.file("../.env")
            if (envFile.exists()) {
                envFile.readLines().forEach { rawLine ->
                    val line = rawLine.trim()
                    if (line.isNotEmpty() && !line.startsWith("#")) {
                        val eqIdx = line.indexOf('=')
                        if (eqIdx > 0 && line.substring(0, eqIdx).trim() == "GOOGLE_MAPS_API_KEY") {
                            mapsApiKey = line.substring(eqIdx + 1).trim()
                                .removeSurrounding("\"")
                                .removeSurrounding("'")
                        }
                    }
                }
            }
        }
        if (mapsApiKey.isEmpty()) {
            logger.warn("WARNING: GOOGLE_MAPS_API_KEY / MAPS_API_KEY is empty; Android Google Maps SDK will have an empty API key placeholder.")
        }
        manifestPlaceholders["MAPS_API_KEY"] = mapsApiKey
    }

    androidResources {
        noCompress += listOf("tflite")
        ignoreAssetsPattern = "!.svn:!.git:!.ds_store:!*.scc:!CVS:!thumbs.db:!picasa.ini:!*~"
    }

    val keystoreProperties = Properties()
    val keystorePropertiesFile = rootProject.file("key.properties")
    val hasReleaseKeystore = keystorePropertiesFile.exists()
    if (hasReleaseKeystore) {
        FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                val storeFilePath = keystoreProperties.getProperty("storeFile")
                if (!storeFilePath.isNullOrBlank()) {
                    storeFile = rootProject.file(storeFilePath)
                }
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    val allowDebugReleaseSigning =
        (project.findProperty("allowDebugReleaseSigning") as String?)
            ?.equals("true", ignoreCase = true) == true

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            if (hasReleaseKeystore) {
                signingConfig = signingConfigs.getByName("release")
            } else if (allowDebugReleaseSigning) {
                logger.warn(
                    "WARNING: android/key.properties not found; signing release build with debug keystore via -PallowDebugReleaseSigning=true.",
                )
                signingConfig = signingConfigs.getByName("debug")
            }
        }
    }

    if (!hasReleaseKeystore && !allowDebugReleaseSigning) {
        gradle.taskGraph.whenReady {
            val runningReleaseTask = allTasks.any { task ->
                val name = task.name.lowercase()
                name.contains("release") &&
                    (name.contains("assemble") ||
                        name.contains("bundle") ||
                        name.contains("package") ||
                        name.contains("sign"))
            }
            if (runningReleaseTask) {
                throw org.gradle.api.GradleException(
                    "Missing android/key.properties for release signing. Copy android/key.properties.example to android/key.properties and configure your upload keystore, or pass -PallowDebugReleaseSigning=true for local unsigned-style testing.",
                )
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    implementation("com.google.mediapipe:tasks-vision:0.10.35")
    implementation("com.google.ar:core:1.57.0")
}

flutter {
    source = "../.."
}
