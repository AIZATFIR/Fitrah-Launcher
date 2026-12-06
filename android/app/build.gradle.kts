plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

val ownerPreviewKeystore = file("${System.getProperty("user.home")}/.android/debug.keystore")

android {
    namespace = "com.aizatfir.fitrah_launcher"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    signingConfigs {
        getByName("debug") {
            isV1SigningEnabled = true
            isV2SigningEnabled = true
        }
        if (ownerPreviewKeystore.exists()) {
            create("ownerPreview") {
                storeFile = ownerPreviewKeystore
                storePassword = "android"
                keyAlias = "androiddebugkey"
                keyPassword = "android"
                isV1SigningEnabled = true
                isV2SigningEnabled = true
            }
        }
    }

    defaultConfig {
        applicationId = "com.aizatfir.fitrah_launcher"
        minSdk = 24
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
        manifestPlaceholders["appName"] = "Fitrah Launcher"
    }

    buildTypes {
        release {
            signingConfig = if (ownerPreviewKeystore.exists()) {
                signingConfigs.getByName("ownerPreview")
            } else {
                signingConfigs.getByName("debug")
            }
            proguardFiles("proguard-rules.pro")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")
}
