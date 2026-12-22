plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.gameplane.gameplane"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.gameplane.gameplane"
        minSdk = 26 // Android 8.0, spec 047 plan
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Release signing: CI writes the project key to a file and passes its
    // path and passwords in GAMEPLANE_ANDROID_* variables. Without them
    // (local builds, or before the key secrets exist) the debug key is used.
    val releaseKeystore = System.getenv("GAMEPLANE_ANDROID_KEYSTORE")
    signingConfigs {
        if (releaseKeystore != null) {
            create("release") {
                storeFile = file(releaseKeystore)
                storePassword = System.getenv("GAMEPLANE_ANDROID_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("GAMEPLANE_ANDROID_KEY_ALIAS")
                keyPassword = System.getenv("GAMEPLANE_ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (releaseKeystore != null) "release" else "debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
