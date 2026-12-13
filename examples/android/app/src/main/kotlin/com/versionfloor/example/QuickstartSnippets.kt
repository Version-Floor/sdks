// Quickstart snippets shown in the docs. Regions are checked by apps/site/scripts/check-snippets.ts.
// This file is not used by the example app: its manifest names no class from here.
package com.versionfloor.example

/*
// region gradle
implementation("com.versionfloor:versionfloor:<VERSION>")
// endregion gradle
// region gradle-compose
implementation("com.versionfloor:versionfloor-compose:<VERSION>")
// endregion gradle-compose
*/

// region configure
import android.app.Application
import com.versionfloor.VersionFloor
import com.versionfloor.ui.VersionFloorPresenter

class MyApp : Application() {
  override fun onCreate() {
    super.onCreate()
    VersionFloor.configure(
      this,
      if (BuildConfig.DEBUG) "<YOUR_TESTING_APP_KEY>" else "<YOUR_PRODUCTION_APP_KEY>",
    )
    // Draws the default screens over View activities; without it the SDK stays headless.
    VersionFloorPresenter.attach(this)
  }
}
// endregion configure

class LocalDevelopmentApp : Application() {
  override fun onCreate() {
    super.onCreate()
    // region local
    // From an Android emulator, use http://10.0.2.2:8788 instead of localhost.
    VersionFloor.configure(
      this,
      if (BuildConfig.DEBUG) "<YOUR_TESTING_APP_KEY>" else "<YOUR_PRODUCTION_APP_KEY>",
      com.versionfloor.VersionFloorOptions.Builder().baseUrl("http://localhost:8788").build(),
    )
    // endregion local
  }
}

suspend fun readHeadless() {
  // region headless
  val current = VersionFloor.decision.value // StateFlow<Decision>
  val fresh = VersionFloor.check(force = true) // suspend, never throws
  // endregion headless
}

suspend fun onOwnBackendOutage() {
  // region check-force
  // Call this when your own backend reports an outage.
  VersionFloor.check(force = true)
  // endregion check-force
}
