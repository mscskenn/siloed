allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// Spike only: biometric_storage 5.0.1 compiles against android-31 but its androidx.biometric
// dependency needs 33+. Force compileSdk 36 on plugin library modules.
subprojects {
    val force = Action<Project> {
        extensions.findByName("android")?.let { ext ->
            if (ext is com.android.build.gradle.LibraryExtension) ext.compileSdk = 36
        }
    }
    if (state.executed) force.execute(this) else afterEvaluate(force)
}

// Spike only (Task 1C): tflite_flutter 0.12.1 sets Java 11 for javac, but AGP 9's built-in Kotlin
// compiles with the JDK's own target (25), so Gradle stops with "Inconsistent JVM-target compatibility
// (11) vs (25)". Align the Kotlin JVM target of that one plugin module with its Java target (11).
subprojects {
    if (name == "tflite_flutter") {
        tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinJvmCompile>().configureEach {
            compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11)
        }
    }
}
