# The test APK shares these libraries with the app, so R8 must not strip them from the app.
# The SDK classes (dev.versionfloor) stay minified, which is what the run checks.
-keep class kotlin.** { *; }
-keep class kotlinx.coroutines.** { *; }
-keep class androidx.tracing.** { *; }
-dontwarn kotlin.**
