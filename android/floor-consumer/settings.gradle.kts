// A consumer on the lowest supported Kotlin (D-111). Run publishToMavenLocal in the parent build first.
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
        mavenLocal {
            content { includeGroup("com.versionfloor") }
        }
        google()
        mavenCentral()
    }
}

rootProject.name = "versionfloor-floor-consumer"
