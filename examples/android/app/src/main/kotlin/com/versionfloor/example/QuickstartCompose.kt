// Quickstart snippet shown in the docs. Regions are checked by apps/site/scripts/check-snippets.ts.
// This file is not used by the example app: its manifest names no class from here.
package com.versionfloor.example

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import com.versionfloor.compose.VersionFloor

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
