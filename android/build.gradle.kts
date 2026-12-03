//  الجذر العام لمشروع الأندرويد
import org.gradle.api.tasks.Delete
import org.gradle.api.file.Directory

buildscript {
    // تعريف المتغيرات التي تحتاجها بعض الإضافات القديمة (مثل geolocator_android)
    extra.apply {
        set("compileSdkVersion", 36)
        set("targetSdkVersion", 36)
        set("minSdkVersion", 24)
        set("kotlin_version", "2.2.21")
    }

    repositories {
        google {
            content {
                includeGroupByRegex("com\\.android(\\..*)?")
                includeGroupByRegex("androidx\\.databinding(\\..*)?")
                includeGroupByRegex("com\\.google\\.testing\\.platform(\\..*)?")
            }
        }
        mavenCentral {
            content {
                excludeGroupByRegex("com\\.android(\\..*)?")
                excludeGroupByRegex("androidx\\.databinding(\\..*)?")
                excludeGroupByRegex("com\\.google\\.testing\\.platform(\\..*)?")
            }
        }
    }

    dependencies {
        classpath("com.android.tools.build:gradle:8.11.1")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:2.2.21")
    }
}

//  تغيير مسار build directory (من Flutter)
val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

//  بعض الإضافات تتطلب التأكد من تقييم app قبل البقية
subprojects {
    project.evaluationDependsOn(":app")
}

//  أمر clean لحذف مجلدات build
tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
