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

// biometric_storage 5.0.1 compiles against android-31, but its androidx.biometric dependency
// needs compileSdk 33 or higher. Force compileSdk 36 on plugin library modules.
subprojects {
    val force = Action<Project> {
        extensions.findByName("android")?.let { ext ->
            if (ext is com.android.build.gradle.LibraryExtension) ext.compileSdk = 36
        }
    }
    if (state.executed) force.execute(this) else afterEvaluate(force)
}
