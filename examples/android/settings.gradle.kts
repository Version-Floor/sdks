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
    versionCatalogs {
        create("libs") {
            from(files("../../android/gradle/libs.versions.toml"))
        }
    }
}

rootProject.name = "versionfloor-example"
include(":app")

// The SDK comes from the repository sources, not from Maven Central.
includeBuild("../../android") {
    dependencySubstitution {
        substitute(module("dev.versionfloor:versionfloor")).using(project(":versionfloor"))
        substitute(module("dev.versionfloor:versionfloor-compose")).using(project(":versionfloor-compose"))
    }
}
