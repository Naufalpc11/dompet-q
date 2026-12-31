plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.dompetq.dompetq"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.dompetq.dompetq"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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

// Copy directly from Gradle's fresh release output (outputs/apk/release/)
// because Flutter populates build/app/outputs/flutter-apk/ only AFTER
// assembleRelease finishes.
tasks.matching { it.name == "assembleRelease" }.configureEach {
    doLast {
        val gradleApk = layout.buildDirectory.file("outputs/apk/release/app-release.apk").get().asFile
        val flutterApkDir = rootProject.projectDir.parentFile.resolve("build/app/outputs/flutter-apk")
        val targetApk = flutterApkDir.resolve("dompetQ-release.apk")
        if (gradleApk.exists()) {
            flutterApkDir.mkdirs()
            gradleApk.copyTo(targetApk, overwrite = true)
            println("Copied release APK to: ${targetApk.absolutePath}")
        }
    }
}
