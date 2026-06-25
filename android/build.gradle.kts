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

// Several third-party plugins (receive_sharing_intent 1.8.x → Java 1.8,
// fluttertoast → Java 11, …) compile against a Java target that differs from the
// Kotlin compiler's default under this machine's JDK 21. The produced bytecode
// is fully compatible (a JVM-17 app happily consumes 11/1.8 classes), but
// Gradle's strict "Inconsistent JVM Target Compatibility" check aborts the build
// purely because the two task targets are not byte-identical.
//
// AGP forbids `--release`, and the Java toolchain's languageVersion is already
// finalized by the Flutter Gradle plugin, so neither of those levers is usable
// here. Instead we relax the Kotlin compiler's JVM-target *validation* from an
// error to a warning via `kotlin.jvm.target.validation.mode=warning` in
// android/gradle.properties, which lets each module keep its own (compatible)
// target without aborting the build.

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
