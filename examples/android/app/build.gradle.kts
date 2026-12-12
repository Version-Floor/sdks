plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
}

import java.util.Properties

// -PvgBaseUrl=http://10.0.2.2:8787 -PvgAppKey=vf_pub_... (see README.md)
val vgBaseUrl = (findProperty("vgBaseUrl") as String?) ?: "http://10.0.2.2:8787"
val vgAppKey = (findProperty("vgAppKey") as String?) ?: "vf_pub_a1B2c3D4e5F6g7H8i9J0k1L2"
// Smoke runs only: every activity start forces a fetch, so the cache TTL cannot hide a switched fixture.
val vgForceCheckOnStart = ((findProperty("vgForceCheckOnStart") as String?) ?: "false").toBoolean()
val sdkVersion = Properties().apply { file("../../../android/gradle.properties").inputStream().use { load(it) } }
    .getProperty("VERSION_NAME")

android {
    namespace = "com.versionfloor.example"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.versionfloor.example"
        minSdk = 23
        targetSdk = 35
        versionCode = 1
        versionName = "1.0.0"
        buildConfigField("String", "VG_BASE_URL", "\"${vgBaseUrl.replace("\"", "")}\"")
        buildConfigField("String", "VG_APP_KEY", "\"${vgAppKey.replace("\"", "")}\"")
        buildConfigField("boolean", "VG_FORCE_CHECK_ON_START", vgForceCheckOnStart.toString())
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        testInstrumentationRunnerArguments["vgBaseUrl"] = vgBaseUrl
        testProguardFiles("proguard-test.pro")
    }

    buildTypes {
        // Release with R8 on, signed with the debug key, for the minified smoke run (scripts/smoke.sh --minified).
        create("smokeRelease") {
            initWith(getByName("release"))
            isMinifyEnabled = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-smoke.pro")
            signingConfig = signingConfigs.getByName("debug")
            matchingFallbacks += "release"
        }
    }

    testBuildType = (findProperty("vgTestBuildType") as String?) ?: "debug"

    buildFeatures {
        buildConfig = true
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

dependencies {
    implementation("com.versionfloor:versionfloor:$sdkVersion")
    implementation("com.versionfloor:versionfloor-compose:$sdkVersion")
    implementation(libs.activity.compose)
    implementation(libs.compose.ui)
    implementation(libs.compose.foundation)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.ext.junit)
    androidTestImplementation(libs.uiautomator)
}
