// Touches each public shape so the floor compiler reads the SDK, coroutines and Compose metadata.
package floor

import android.app.Application
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import com.versionfloor.Decision
import com.versionfloor.DecisionStatus
import com.versionfloor.VersionFloor
import com.versionfloor.VersionFloorOptions
import com.versionfloor.compose.VersionFloor as VersionFloorGate
import com.versionfloor.compose.rememberVersionFloorDecision
import com.versionfloor.ui.VersionFloorPresenter
import kotlinx.coroutines.flow.first

class ConsumerApp : Application() {
    override fun onCreate() {
        super.onCreate()
        val options = VersionFloorOptions.Builder().baseUrl("https://check.versionfloor.com").build()
        VersionFloor.configure(this, "app-key", options)
        VersionFloorPresenter.attach(this)
        VersionFloor.check { decision -> println(decision.status) }
    }
}

suspend fun readDecisions(): List<Any> = listOf(
    VersionFloor.check(force = true),
    VersionFloor.decision.first { it.status != Decision.FALLBACK.status },
    DecisionStatus.entries,
)

class ConsumerActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            VersionFloorGate {
                rememberVersionFloorDecision()
            }
        }
    }
}
