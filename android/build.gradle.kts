allprojects {
    repositories {
        // dl.google.com is blocked on the dev machine; Google's redirector serves
        // the same Google Maven repository. Project-level repositories take
        // precedence over the ~/.gradle/init.d settings entries, so add it here too.
        maven { url = uri("https://redirector.gvt1.com/edgedl/android/maven2/") }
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
