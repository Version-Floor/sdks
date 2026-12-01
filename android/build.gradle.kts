import com.vanniktech.maven.publish.MavenPublishBaseExtension

plugins {
    alias(libs.plugins.android.library) apply false
    alias(libs.plugins.kotlin.android) apply false
    alias(libs.plugins.kotlin.compose) apply false
    alias(libs.plugins.dokka) apply false
    alias(libs.plugins.maven.publish) apply false
    alias(libs.plugins.binary.compatibility.validator)
}

apiValidation {
    nonPublicMarkers.add("dev.versionfloor.VersionFloorInternalApi")
}

val groupId = providers.gradleProperty("GROUP").get()
val versionName = providers.gradleProperty("VERSION_NAME").get()
// Signing only when a key is supplied (CI secret or local gradle.properties).
val hasSigningKey = providers.gradleProperty("signingInMemoryKey").isPresent

subprojects {
    plugins.withId("com.vanniktech.maven.publish") {
        extensions.configure<MavenPublishBaseExtension> {
            publishToMavenCentral()
            if (hasSigningKey) signAllPublications()
            coordinates(groupId, project.name, versionName)
            pom {
                url.set("https://example.invalid/versionfloor")
                licenses {
                    license {
                        name.set("MIT License")
                        url.set("https://opensource.org/licenses/MIT")
                        distribution.set("repo")
                    }
                }
                developers {
                    developer {
                        id.set("versionfloor")
                        name.set("VersionFloor")
                        url.set("https://example.invalid/versionfloor")
                    }
                }
                scm {
                    url.set("https://example.invalid/versionfloor/sdks")
                    connection.set("scm:git:git://example.invalid/versionfloor/sdks.git")
                    developerConnection.set("scm:git:ssh://git@example.invalid/versionfloor/sdks.git")
                }
            }
        }
    }
    plugins.withId("org.jetbrains.dokka") {
        // Undocumented public declarations fail the build, not only the release.
        tasks.matching { it.name == "check" }.configureEach { dependsOn("dokkaGeneratePublicationHtml") }
        extensions.configure<org.jetbrains.dokka.gradle.DokkaExtension> {
            dokkaSourceSets.configureEach {
                reportUndocumented.set(true)
                // The variant source sets repeat the main roots and Dokka rejects the overlap.
                if (name == "release" || name == "debug") suppress.set(true)
            }
            dokkaPublications.configureEach {
                failOnWarning.set(true)
            }
        }
    }
}
