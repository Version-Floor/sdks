package dev.versionfloor.example

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import dev.versionfloor.ListenerHandle
import dev.versionfloor.VersionFloor

/** A plain View activity: the presenter draws the screens over it. */
class ViewActivity : Activity() {
    private var listener: ListenerHandle? = null

    override fun onStart() {
        super.onStart()
        forceFreshCheckForSmoke()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val status = TextView(this).apply { textSize = 18f }
        val open = Button(this).apply {
            text = "Open the Compose screen"
            setOnClickListener { startActivity(Intent(this@ViewActivity, ComposeActivity::class.java)) }
        }
        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(48, 96, 48, 48)
            addView(TextView(this@ViewActivity).apply { text = "View activity (presenter)"; textSize = 22f })
            addView(status)
            addView(open)
        }
        setContentView(column)
        listener = VersionFloor.addDecisionListener { status.text = "Status: ${it.status}, source: ${it.source}" }
        status.text = "Status: ${VersionFloor.decision.value.status}"
    }

    override fun onDestroy() {
        listener?.remove()
        super.onDestroy()
    }
}
