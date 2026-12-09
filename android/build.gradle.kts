allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// Some plugins still declare Java 8, and javac warns that source and target 8
// are obsolete on every build. `printing` 5.15.1 is the one here, it is already
// the latest release, and its Android side is pure Java with no Kotlin target
// to disagree with, so its library module is raised to the 17 the app uses.
//
// The window for this is narrow. The compile task takes its compatibility from
// the `android` extension, so setting it on the task is overwritten; `--release`
// is rejected because it would break the bootclasspath for Android APIs;
// setting it as the plugin is applied is overwritten by the module's own
// `android` block; and by `projectsEvaluated` the extension is finalized. That
// leaves `afterEvaluate`, registered here before anything forces a project to
// evaluate. Delete this when the plugins catch up; the warnings coming back is
// the signal that one of them has not.
subprojects {
    afterEvaluate {
        extensions
            .findByType(com.android.build.api.dsl.LibraryExtension::class.java)
            ?.compileOptions {
                sourceCompatibility = JavaVersion.VERSION_17
                targetCompatibility = JavaVersion.VERSION_17
            }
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
