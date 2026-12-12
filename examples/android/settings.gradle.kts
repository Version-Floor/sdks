pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

// -PuseMavenLocal=true resolves the SDK from ~/.m2 (publishToMavenLocal) instead of the repository sources.
val useMavenLocal = providers.gradleProperty("useMavenLocal").map { it.toBoolean() }.getOrElse(false)

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        if (useMavenLocal) {
            mavenLocal {
                content { includeGroup("com.versionfloor") }
            }
        }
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

// By default the SDK comes from the repository sources, not from Maven Central.
if (!useMavenLocal) {
    includeBuild("../../android") {
        dependencySubstitution {
            substitute(module("com.versionfloor:versionfloor")).using(project(":versionfloor"))
            substitute(module("com.versionfloor:versionfloor-compose")).using(project(":versionfloor-compose"))
        }
    }
}
