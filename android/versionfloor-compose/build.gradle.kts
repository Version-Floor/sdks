import org.jetbrains.kotlin.gradle.dsl.KotlinVersion

plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.dokka)
    alias(libs.plugins.maven.publish)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "com.versionfloor.compose"
    compileSdk = 36
    resourcePrefix = "vf_"

    defaultConfig {
        minSdk = 23
        testOptions.targetSdk = 35
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    buildTypes {
        release {
            isMinifyEnabled = false
        }
    }

    lint {
        abortOnError = true
        warningsAsErrors = true
        checkDependencies = true
        // Versions are pinned on purpose.
        disable += "GradleDependency"
        // lifecycle 2.9.4 ships lint checks built for an older Kotlin analysis API.
        disable += "ObsoleteLintCustomCheck"
    }

    testOptions {
        unitTests {
            isIncludeAndroidResources = true
            all {
                val contractDir = rootProject.file("../contract")
                it.inputs.dir(contractDir.resolve("fixtures"))
                it.systemProperty("versionfloor.contract.dir", contractDir.absolutePath)
            }
        }
    }
}

kotlin {
    explicitApi()
    // Consumers need Kotlin 2.1 or later (D-111); ../floor-consumer proves it in CI.
    coreLibrariesVersion = "2.2.21"
    compilerOptions {
        languageVersion.set(KotlinVersion.KOTLIN_2_2)
        apiVersion.set(KotlinVersion.KOTLIN_2_2)
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11)
    }
}

mavenPublishing {
    pom {
        name.set("VersionFloor Android SDK for Compose")
        description.set("Jetpack Compose gate and default screens for the VersionFloor Android SDK.")
        inceptionYear.set("2026")
    }
}

dependencies {
    api(project(":versionfloor"))
    api(libs.compose.runtime)
    api(libs.compose.ui)
    implementation(libs.compose.foundation)
    implementation(libs.activity.compose)

    testImplementation(libs.junit)
    testImplementation(libs.robolectric)
    testImplementation(libs.androidx.test.core)
    testImplementation(libs.coroutines.test)
    testImplementation(libs.compose.ui.test.junit4)
    debugImplementation(libs.compose.ui.test.manifest)
}
