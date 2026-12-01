plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
}

// -PvgBaseUrl=http://10.0.2.2:8787 -PvgAppKey=vf_pub_... (see README.md)
val vgBaseUrl = (findProperty("vgBaseUrl") as String?) ?: "http://10.0.2.2:8787"
val vgAppKey = (findProperty("vgAppKey") as String?) ?: "vf_pub_a1B2c3D4e5F6g7H8i9J0k1L2"

android {
    namespace = "dev.versionfloor.example"
    compileSdk = 36

    defaultConfig {
        applicationId = "dev.versionfloor.example"
        minSdk = 23
        targetSdk = 35
        versionCode = 1
        versionName = "1.0.0"
        buildConfigField("String", "VG_BASE_URL", "\"${vgBaseUrl.replace("\"", "")}\"")
        buildConfigField("String", "VG_APP_KEY", "\"${vgAppKey.replace("\"", "")}\"")
    }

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
    implementation("dev.versionfloor:versionfloor")
    implementation("dev.versionfloor:versionfloor-compose")
    implementation(libs.activity.compose)
    implementation(libs.compose.ui)
    implementation(libs.compose.foundation)
}
