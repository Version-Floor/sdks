package com.versionfloor.example

import android.app.Activity
import android.app.Application
import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.Until
import java.net.URL
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/**
 * Black-box smoke against tools/stub-server.mjs (started by scripts/smoke.sh). Uses only text and
 * component names, so it also runs against the minified build.
 */
class SmokeTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context: Context = instrumentation.targetContext
    private val device = UiDevice.getInstance(instrumentation)
    private val stub = InstrumentationRegistry.getArguments().getString("vgBaseUrl")
        ?: error("vgBaseUrl instrumentation argument is missing")

    @Before
    fun setUp() {
        setFixture("force_update")
        device.pressHome()
    }

    private fun setFixture(name: String) {
        val body = URL("$stub/__set?fixture=$name").openStream().use { it.readBytes().decodeToString() }
        assertTrue("stub answered: $body", body == "ok")
    }

    // Started from the shell: an app in the background may not start its own activities.
    private fun start(activity: String, flags: Int) {
        device.executeShellCommand("am start -n ${context.packageName}/.$activity -f $flags")
    }

    private fun waitFor(timeout: Long = 15_000, text: String) =
        device.wait(Until.hasObject(By.text(text)), timeout)

    // A resume without a stop is no foreground transition, and a slow emulator stops late: wait for it.
    private fun pressHomeAndAwaitStop() {
        val stopped = CountDownLatch(1)
        val app = context.applicationContext as Application
        val callbacks = object : Application.ActivityLifecycleCallbacks {
            override fun onActivityStopped(activity: Activity) = stopped.countDown()
            override fun onActivityCreated(activity: Activity, state: Bundle?) = Unit
            override fun onActivityStarted(activity: Activity) = Unit
            override fun onActivityResumed(activity: Activity) = Unit
            override fun onActivityPaused(activity: Activity) = Unit
            override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) = Unit
            override fun onActivityDestroyed(activity: Activity) = Unit
        }
        app.registerActivityLifecycleCallbacks(callbacks)
        try {
            device.pressHome()
            assertTrue("activity stopped", stopped.await(30, TimeUnit.SECONDS))
        } finally {
            app.unregisterActivityLifecycleCallbacks(callbacks)
        }
        // The process lifecycle reports the stop 700 ms after the last pause.
        Thread.sleep(1_500)
    }

    private fun forceUpdateCase(activity: String, home: String) {
        start(activity, Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        assertTrue("title", waitFor(text = "Update required"))
        assertTrue("button", device.hasObject(By.text("Update")))

        // A tap on the scrim above the card does nothing.
        device.click(device.displayWidth / 2, device.displayHeight / 12)
        Thread.sleep(1_000)
        assertTrue("title stays after scrim tap", device.hasObject(By.text("Update required")))

        device.pressBack()
        Thread.sleep(1_500)
        assertTrue("title stays after back", device.hasObject(By.text("Update required")))
        assertTrue("button stays after back", device.hasObject(By.text("Update")))

        setFixture("ok")
        pressHomeAndAwaitStop()
        start(activity, Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
        assertTrue("screen gone", device.wait(Until.gone(By.text("Update required")), 15_000))
        assertTrue("home content", device.wait(Until.hasObject(By.textContains(home)), 15_000))
    }

    @Test
    fun forceUpdateOnViewActivity() = forceUpdateCase("ViewActivity", "View activity (presenter)")

    @Test
    fun forceUpdateOnComposeActivity() = forceUpdateCase("ComposeActivity", "Compose activity (gate)")
}
