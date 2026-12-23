allprojects {
    configurations.all {
        resolutionStrategy.force("androidx.test:runner:1.3.0")
    }
    repositories {
        // 与 settings.gradle.kts 一致：镜像优先，官方源兜底。
        // 理由见 settings.gradle.kts 的注释——海外直连 dl.google.com
        // 也出现过三次重试全失败。
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/public") }
        maven { url = uri("https://dl.google.com/dl/android/maven2/") }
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