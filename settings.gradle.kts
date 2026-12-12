// Lets Android Code Studio / Android Studio open the repo root directly.
// The real Android project lives in apps/android (it can also be opened on its own).
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "Hivvo"
include(":app")
project(":app").projectDir = file("apps/android/app")
