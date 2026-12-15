import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.abstracdev.kissmusic"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion
    // Load keystore properties if present (local file - NOT committed)
    val keystorePropertiesFile = rootProject.file("key.properties")
    val keystoreProperties = Properties()
    val hasKeystore = keystorePropertiesFile.exists()
    if (hasKeystore) {
        keystoreProperties.load(keystorePropertiesFile.inputStream())
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.abstracdev.kissmusic"
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Sign Play uploads with the local upload key.
            if (hasKeystore) {
                signingConfig = signingConfigs.create("release").apply {
                    storeFile = file(keystoreProperties["storeFile"] as String)
                    storePassword = keystoreProperties["storePassword"] as String
                    keyAlias = keystoreProperties["keyAlias"] as String
                    keyPassword = keystoreProperties["keyPassword"] as String
                }
                signingConfig = signingConfigs.getByName("release")
            }

            // Enable code shrinking/obfuscation and resource shrinking for releases.
            // If you get missing-class errors, add appropriate keep rules in
            // `proguard-rules.pro` and re-run the build.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android.txt"),
                "proguard-rules.pro"
            )
        }
    }

    // NOTE: ABI splits removed here to avoid conflicts with NDK/Flutter
    // configuration. Use `flutter build apk --split-per-abi` or
    // build an AAB (`flutter build appbundle`) which the Play Store will
    // optimize per device automatically.

    // Packaging options to reduce duplicated metadata and use modern native lib packaging.
    packagingOptions {
        jniLibs {
            useLegacyPackaging = false
        }
        resources {
            excludes += setOf(
                "META-INF/DEPENDENCIES",
                "META-INF/LICENSE",
                "META-INF/LICENSE.txt",
                "META-INF/NOTICE",
                "META-INF/NOTICE.txt"
            )
        }
    }
}

flutter {
    source = "../.."
}
