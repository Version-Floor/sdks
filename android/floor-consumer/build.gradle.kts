// The Kotlin version here is the published floor: raise it only with a new owner decision.
plugins {
    id("com.android.application") version "8.13.2"
    id("org.jetbrains.kotlin.android") version "2.1.0"
    id("org.jetbrains.kotlin.plugin.compose") version "2.1.0"
}

android {
    namespace = "com.versionfloor.floor"
    compileSdk = 36

    defaultConfig {
        minSdk = 23
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11)
    }
}

val sdkVersion = file("../gradle.properties").readLines()
    .first { it.startsWith("VERSION_NAME=") }.substringAfter('=')

dependencies {
    implementation("com.versionfloor:versionfloor:$sdkVersion")
    implementation("com.versionfloor:versionfloor-compose:$sdkVersion")
    implementation("androidx.activity:activity-compose:1.12.4")
}
