package dev.versionfloor.example

import android.app.Application
import dev.versionfloor.VersionFloor
import dev.versionfloor.VersionFloorOptions
import dev.versionfloor.ui.VersionFloorPresenter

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
