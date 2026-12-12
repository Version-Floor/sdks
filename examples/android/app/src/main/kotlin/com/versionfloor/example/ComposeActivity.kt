package com.versionfloor.example

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.versionfloor.compose.VersionFloor
import com.versionfloor.compose.rememberVersionFloorDecision

/** A Compose activity: the gate draws the screens, and the presenter skips this activity. */
class ComposeActivity : ComponentActivity() {
    override fun onStart() {
        super.onStart()
        forceFreshCheckForSmoke()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            VersionFloor {
                val decision by rememberVersionFloorDecision()
                Box(Modifier.fillMaxSize().safeDrawingPadding().padding(24.dp)) {
                    BasicText("Compose activity (gate)\nStatus: ${decision.status}, source: ${decision.source}")
                }
            }
        }
    }
}
