package com.versionfloor.example

import android.app.Application
import com.versionfloor.VersionFloor
import com.versionfloor.VersionFloorOptions
import com.versionfloor.ui.VersionFloorPresenter

class ExampleApp : Application() {
    override fun onCreate() {
        super.onCreate()
        VersionFloor.configure(
            this,
            BuildConfig.VG_APP_KEY,
            VersionFloorOptions.Builder().baseUrl(BuildConfig.VG_BASE_URL).build(),
        )
        // Shows the default screens over View activities. The Compose activity hosts its own gate.
        VersionFloorPresenter.attach(this)
    }
}

/** Smoke runs only: a fetch that skips the cache, queued behind the check the foreground trigger starts. */
fun forceFreshCheckForSmoke() {
    if (BuildConfig.VG_FORCE_CHECK_ON_START) VersionFloor.check { VersionFloor.check(true) {} }
}
