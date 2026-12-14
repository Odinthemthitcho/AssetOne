plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signForUpload = providers.environmentVariable("ASSETONE_SIGN_RELEASE")
    .orElse(providers.gradleProperty("assetoneSignRelease")).orNull == "true"
val previewBuild = providers.environmentVariable("ASSETONE_PREVIEW_BUILD").orNull
    ?.toBoolean() ?: project.hasProperty("assetonePreview")

android {
    namespace = "com.example.assetone"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Keep the original application ID for existing installations.
        applicationId = "com.example.assetone"
        manifestPlaceholders["assetoneLabel"] = "AssetOne"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = maxOf(36, flutter.targetSdkVersion)
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (signForUpload) {
        signingConfigs.create("upload") {
            fun required(name: String): String =
                providers.environmentVariable(name).orNull?.takeIf { it.isNotBlank() }
                    ?: error("Missing $name for AssetOne upload signing")
            storeFile = file(required("ASSETONE_UPLOAD_STORE_FILE"))
            storePassword = required("ASSETONE_UPLOAD_STORE_PASSWORD")
            keyAlias = required("ASSETONE_UPLOAD_KEY_ALIAS")
            keyPassword = required("ASSETONE_UPLOAD_KEY_PASSWORD")
        }
    }

    buildTypes {
        debug {
            if (previewBuild) {
                applicationIdSuffix = ".preview"
                manifestPlaceholders["assetoneLabel"] = "AssetOne Test"
            }
        }
        release {
            if (signForUpload) signingConfig = signingConfigs.getByName("upload")
            isMinifyEnabled = true
            isShrinkResources = true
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
