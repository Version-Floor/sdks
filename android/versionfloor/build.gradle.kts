plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.android)
}

android {
    namespace = "dev.versionfloor"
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
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11)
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
