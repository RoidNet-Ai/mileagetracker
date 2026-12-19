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

// Android lint's release check crashes inside lint's own JavaDoc parser on the
// image_picker plugin's Java sources: NoSuchMethodError in
// JavaDocParser.parseDataItem, thrown by the CommentDetector. That is a bug in
// lint, not a finding about this code, and it fails every release build before
// the APK is packaged. The gate is off here until the plugin or the Android
// Gradle plugin catches up; flutter analyze and the Dart tests still run.
subprojects {
    tasks.matching { it.name.startsWith("lintVital") }.configureEach {
        enabled = false
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
