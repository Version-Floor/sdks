import org.jetbrains.kotlin.gradle.dsl.KotlinVersion

plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.dokka)
    alias(libs.plugins.maven.publish)
}

android {
    namespace = "com.versionfloor"
    compileSdk = 36
    resourcePrefix = "vf_"

    defaultConfig {
        minSdk = 23
        testOptions.targetSdk = 35
        // lifecycle-process 2.9.4 needs compileSdk 34; without this AGP writes the module's own 36.
        aarMetadata { minCompileSdk = 34 }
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
        // compileSdk 37 is not installed on the build machine; versions are pinned on purpose.
        disable += "GradleDependency"
        // lifecycle 2.9.4 ships lint checks built for an older Kotlin analysis API.
        disable += "ObsoleteLintCustomCheck"
    }

    testOptions {
        unitTests {
            isIncludeAndroidResources = true
            all {
                val contractDir = rootProject.file("../contract")
                it.inputs.dir(contractDir.resolve("scenarios"))
                it.inputs.dir(contractDir.resolve("fixtures"))
                it.systemProperty("versionfloor.contract.dir", contractDir.absolutePath)
            }
        }
    }
}

kotlin {
    explicitApi()
    // Consumers need Kotlin 2.1 or later; ../floor-consumer proves it in CI.
    coreLibrariesVersion = "2.2.21"
    compilerOptions {
        languageVersion.set(KotlinVersion.KOTLIN_2_2)
        apiVersion.set(KotlinVersion.KOTLIN_2_2)
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11)
    }
}

mavenPublishing {
    pom {
        name.set("VersionFloor Android SDK")
        description.set("Force update, soft update and maintenance mode for Flutter, React Native, iOS and Android.")
        inceptionYear.set("2026")
    }
}

dependencies {
    api(libs.coroutines.core)
    implementation(libs.lifecycle.process)

    testImplementation(libs.junit)
    testImplementation(libs.org.json)
    testImplementation(libs.robolectric)
    testImplementation(libs.androidx.test.core)
    testImplementation(libs.coroutines.test)
}

// Runtime classpath allowlist: Kotlin stdlib, kotlinx-coroutines, lifecycle-process and their
// transitive AndroidX artifacts (plus the annotation jars and the empty listenablefuture stub they pull in).
val verifyRuntimeClasspath = tasks.register("verifyRuntimeClasspath") {
    val classpath = configurations.named("releaseRuntimeClasspath")
    doLast {
        val allowed = listOf("org.jetbrains.kotlin:", "org.jetbrains.kotlinx:", "org.jetbrains:", "org.jspecify:", "com.google.guava:listenablefuture", "androidx.")
        val modules = classpath.get().resolvedConfiguration.resolvedArtifacts
            .map { "${it.moduleVersion.id.group}:${it.moduleVersion.id.name}" }
        val unexpected = modules.filter { id -> allowed.none { id.startsWith(it) } }
        check(unexpected.isEmpty()) { "Unexpected runtime dependencies: $unexpected" }
        check(modules.any { it.startsWith("androidx.lifecycle:lifecycle-process") }) { "lifecycle-process missing" }
        check(modules.any { it.startsWith("org.jetbrains.kotlinx:kotlinx-coroutines-core") }) { "coroutines missing" }
    }
}

tasks.matching { it.name == "test" }.configureEach { dependsOn(verifyRuntimeClasspath) }

// Release AAR budget: 150 KB = 153,600 bytes.
val checkAarSize = tasks.register("checkAarSize") {
    val aar = layout.buildDirectory.file("outputs/aar/versionfloor-release.aar")
    val limit = providers.gradleProperty("aarSizeLimit").map(String::toLong).orElse(153_600L)
    dependsOn("assembleRelease")
    doLast {
        val size = aar.get().asFile.length()
        println("Release AAR size: $size bytes (limit ${limit.get()})")
        check(size <= limit.get()) { "Release AAR is $size bytes, over the limit of ${limit.get()}" }
    }
}

// The SDK header constant must equal the published version.
val verifySdkVersion = tasks.register("verifySdkVersion") {
    val source = layout.projectDirectory.file("src/main/kotlin/com/versionfloor/Version.kt")
    val expected = providers.gradleProperty("VERSION_NAME")
    doLast {
        val text = source.asFile.readText()
        check(text.contains("SDK_VERSION = \"${expected.get()}\"")) { "Version.kt SDK_VERSION does not match VERSION_NAME ${expected.get()}" }
    }
}

tasks.named("check") { dependsOn(checkAarSize, verifySdkVersion) }
tasks.matching { it.name == "test" }.configureEach { dependsOn(verifySdkVersion) }
