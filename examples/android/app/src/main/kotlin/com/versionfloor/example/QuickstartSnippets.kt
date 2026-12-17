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

import android.graphics.Color
import android.widget.TextView
import com.versionfloor.ui.VersionFloorTheme
import com.versionfloor.ui.VersionFloorUi
import com.versionfloor.ui.VersionFloorViewFactory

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

class ThemedApp : Application() {
  override fun onCreate() {
    super.onCreate()
    // region theme
    val ui = VersionFloorUi.Builder()
      .theme(
        VersionFloorTheme(
          // logo = getDrawable(R.drawable.logo),
          backgroundColor = Color.parseColor("#101828"),
          textColor = Color.WHITE,
          accentColor = Color.parseColor("#7C5CFF"),
          onAccentColor = Color.WHITE,
        ),
      )
      .build()
    VersionFloorPresenter.attach(this, ui)
    // endregion theme
  }
}

class ReplacedScreenApp : Application() {
  override fun onCreate() {
    super.onCreate()
    // region builder
    val ui = VersionFloorUi.Builder()
      .maintenance(
        VersionFloorViewFactory { activity, decision, _ ->
          TextView(activity).apply { text = decision.maintenance?.title ?: "Back soon" }
        },
      )
      .build()
    VersionFloorPresenter.attach(this, ui)
    // endregion builder
  }
}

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
