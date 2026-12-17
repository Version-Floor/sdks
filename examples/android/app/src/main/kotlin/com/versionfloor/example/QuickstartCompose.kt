// Quickstart snippet shown in the docs. Regions are checked by apps/site/scripts/check-snippets.ts.
// This file is not used by the example app: its manifest names no class from here.
package com.versionfloor.example

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import android.graphics.Color
import androidx.compose.foundation.text.BasicText
import com.versionfloor.compose.VersionFloor
import com.versionfloor.ui.VersionFloorTheme

// region compose
class MainActivity : ComponentActivity() {
  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    setContent {
      VersionFloor {
        MyContent()
      }
    }
  }
}
// endregion compose

@androidx.compose.runtime.Composable
private fun MyContent() {}

@androidx.compose.runtime.Composable
private fun ThemedGate() {
  // region compose-theme
  VersionFloor(
    theme = VersionFloorTheme(
      backgroundColor = Color.parseColor("#101828"),
      textColor = Color.WHITE,
      accentColor = Color.parseColor("#7C5CFF"),
      onAccentColor = Color.WHITE,
    ),
  ) {
    MyContent()
  }
  // endregion compose-theme
}

@androidx.compose.runtime.Composable
private fun ReplacedScreenGate() {
  // region compose-builder
  VersionFloor(
    maintenance = { decision, _ -> BasicText(decision.maintenance?.title ?: "Back soon") },
  ) {
    MyContent()
  }
  // endregion compose-builder
}
