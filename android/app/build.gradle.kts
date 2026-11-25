import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

android {
    namespace = "com.mscskenn.dockeeper"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.mscskenn.dockeeper"
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            // Release builds target arm64-v8a only (HONOR X9c); avoids ~73 MB
            // of unused x86_64/armeabi-v7a AAR native libraries (spike row 6).
            ndk {
                abiFilters.clear()
                abiFilters += "arm64-v8a"
            }
            if (hasReleaseKeystore) {
                signingConfig = signingConfigs.getByName("release")
            }
            // Task 12 & 13: keep ONNX Runtime JNI classes & ignore optional ML Kit languages.
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    // AGP 9 still packages transitive AAR JNI libs for other ABIs unless
    // excluded explicitly; strip non-arm64 ABIs for release builds only so
    // x86_64 emulator debug builds keep working.
    val isReleaseBuild = gradle.startParameter.taskNames.any {
        it.contains("Release", ignoreCase = true)
    }
    if (isReleaseBuild) {
        packaging {
            jniLibs {
                excludes += setOf("lib/armeabi-v7a/**", "lib/x86/**", "lib/x86_64/**")
            }
        }
    }
}

gradle.taskGraph.whenReady {
    val buildingReleasePackage = allTasks.any {
        it.name.contains("Release") &&
            (it.name.startsWith("assemble") || it.name.startsWith("bundle") || it.name.startsWith("package"))
    }
    if (buildingReleasePackage && !hasReleaseKeystore) {
        throw GradleException(
            "Missing android/key.properties for release signing. " +
                "Create your release keystore and android/key.properties first (see docs/HANDOVER.md)."
        )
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

// The native device check in MainActivity uses androidx.biometric directly. Same
// version biometric_storage 5.0.1 uses (already in the Gradle cache).
dependencies {
    implementation("androidx.biometric:biometric:1.2.0-alpha05")
}
