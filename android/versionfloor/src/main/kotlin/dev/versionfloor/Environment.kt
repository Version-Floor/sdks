package dev.versionfloor

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build

/** Reads app version, build, locale and OS version from the device. Blocking; run off the main thread. */
internal class AndroidEnvironment(
    private val context: Context,
    private val osVersionReader: () -> String? = { Build.VERSION.RELEASE },
) : Environment {
    override val platform: String = "android"

    override fun locale(): String? {
        val config = context.resources.configuration
        val locale = if (Build.VERSION.SDK_INT >= 24) {
            config.locales.takeIf { !it.isEmpty }?.get(0)
        } else {
            @Suppress("DEPRECATION")
            config.locale
        }
        return locale?.toLanguageTag()?.takeIf { it.isNotEmpty() && it != "und" }
    }

    override fun osVersion(): String? = osVersionReader()

    override fun packageInfo(): PackageDetails {
        val pm = context.packageManager
        val info = if (Build.VERSION.SDK_INT >= 33) {
            pm.getPackageInfo(context.packageName, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageInfo(context.packageName, 0)
        }
        val build = if (Build.VERSION.SDK_INT >= 28) {
            info.longVersionCode.toString()
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toString()
        }
        return PackageDetails(info.versionName, build)
    }
}
