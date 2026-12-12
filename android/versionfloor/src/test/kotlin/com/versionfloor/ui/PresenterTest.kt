package com.versionfloor.ui

import android.app.Activity
import android.app.Application
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.ResolveInfo
import android.net.Uri
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.widget.Button
import android.widget.TextView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import androidx.test.core.app.ApplicationProvider
import com.versionfloor.Decision
import com.versionfloor.DecisionListener
import com.versionfloor.DecisionSource
import com.versionfloor.DecisionStatus
import com.versionfloor.Dependencies
import com.versionfloor.FakeClock
import com.versionfloor.ListenerHandle
import com.versionfloor.MemoryStorage
import com.versionfloor.ParsedResponse
import com.versionfloor.ScriptedTransport
import com.versionfloor.TEST_APP_KEY
import com.versionfloor.TestEnvironment
import com.versionfloor.VersionFloor
import com.versionfloor.VersionFloorInternalApi
import com.versionfloor.VersionFloorOptions
import com.versionfloor.directPoster
import com.versionfloor.fixture
import com.versionfloor.fixtureBytes
import java.util.TimeZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestCoroutineScheduler
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowDialog

internal class FakeBackend(override var decision: Decision = Decision.FALLBACK) : PresenterBackend {
    private val listeners = mutableListOf<DecisionListener>()
    val checks = mutableListOf<Boolean>()
    var dismissals = 0
    var stores = 0
    var storeResult = true
    var links = 0
    var ttl: Long? = 60
    val errors = mutableListOf<Throwable>()

    override val actions = object : VersionFloorActions {
        override fun openStore(): Boolean = true.also { stores++ }.let { storeResult }

        override fun dismissSoftUpdate() {
            dismissals++
        }

        override fun openMaintenanceLink(): Boolean = true.also { links++ }
    }

    override fun addListener(listener: DecisionListener): ListenerHandle {
        listeners += listener
        return ListenerHandle { listeners -= listener }
    }

    override suspend fun check(force: Boolean): Decision = decision.also { checks += force }

    override fun cacheTtlSeconds(): Long? = ttl

    override fun report(error: Throwable) {
        errors += error
    }

    fun emit(next: Decision) {
        decision = next
        listeners.toList().forEach { it.onDecisionChanged(next) }
    }
}

internal fun decisionOf(fixture: String, shouldPrompt: Boolean = true): Decision {
    val r = ParsedResponse.parseBody(fixtureBytes(fixture))!!
    return Decision(r.status, DecisionSource.NETWORK, shouldPrompt && r.status != DecisionStatus.OK, r.update, r.maintenance, r.revision, r.ruleId, 1L)
}

internal fun textsOf(root: View): List<String> = buildList {
    fun walk(v: View) {
        if (v is TextView) add(v.text.toString())
        if (v is ViewGroup) for (i in 0 until v.childCount) walk(v.getChildAt(i))
    }
    walk(root)
}

internal fun viewsOf(root: View): List<View> = buildList {
    fun walk(v: View) {
        add(v)
        if (v is ViewGroup) for (i in 0 until v.childCount) walk(v.getChildAt(i))
    }
    walk(root)
}

@OptIn(ExperimentalCoroutinesApi::class, VersionFloorInternalApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class PresenterTest {
    private val app: Application = ApplicationProvider.getApplicationContext()
    private val backend = FakeBackend()
    private val scheduler = TestCoroutineScheduler()
    private val scope = CoroutineScope(SupervisorJob() + StandardTestDispatcher(scheduler))
    private lateinit var registry: LifecycleRegistry
    private val owner = object : LifecycleOwner {
        override val lifecycle: Lifecycle get() = registry
    }

    @Before
    fun setUp() {
        registry = LifecycleRegistry.createUnsafe(owner)
    }

    @After
    fun tearDown() {
        VersionFloorPresenter.detachForTesting()
        VersionFloor.resetForTesting()
        ShadowDialog.reset()
        TimeZone.setDefault(null)
    }

    private fun attach(ui: VersionFloorUi = VersionFloorUi()) =
        VersionFloorPresenter.attach(app, ui, backend, scope, registry)!!

    private fun launch(): org.robolectric.android.controller.ActivityController<Activity> =
        Robolectric.buildActivity(Activity::class.java).setup().also { idle() }

    private fun idle() = shadowOf(android.os.Looper.getMainLooper()).idle()

    private fun dialog() = ShadowDialog.getLatestDialog()

    private fun engineShown() = ShadowDialog.getShownDialogs().lastOrNull()?.takeIf { it.isShowing }

    private fun root() = dialog().window!!.decorView

    @Test
    fun eachStateShowsItsDefaultScreenOnTheResumedActivity() {
        val engine = attach()
        backend.decision = decisionOf("force_update.json")
        launch()
        val force = backend.decision.update!!
        assertTrue(dialog().isShowing)
        assertTrue(textsOf(root()).containsAll(listOf(force.title, force.message, force.primaryLabel ?: force.title)))

        backend.emit(decisionOf("maintenance_with_link.json"))
        val maintenance = backend.decision.maintenance!!
        assertTrue(textsOf(root()).containsAll(listOf(maintenance.title, maintenance.message, maintenance.link!!.label)))
        assertEquals(2, ShadowDialog.getShownDialogs().size)

        backend.emit(decisionOf("soft_update.json"))
        val soft = backend.decision.update!!
        assertTrue(textsOf(root()).containsAll(listOf(soft.title, soft.message, soft.primaryLabel!!, soft.secondaryLabel!!)))
        assertNotNull(engine.shownDialog)
    }

    @Test
    fun forceAndMaintenanceAreCardsOverTheDimmedApp() {
        attach()
        backend.decision = decisionOf("force_update.json")
        launch()
        for (fixture in listOf("force_update.json", "maintenance.json")) {
            backend.emit(decisionOf(fixture))
            val attrs = dialog().window!!.attributes
            assertTrue(attrs.width in 1 until app.resources.displayMetrics.widthPixels)
            assertEquals(android.view.ViewGroup.LayoutParams.WRAP_CONTENT, attrs.height)
            assertTrue(attrs.flags and android.view.WindowManager.LayoutParams.FLAG_DIM_BEHIND != 0)
            assertTrue(attrs.dimAmount > 0f)
        }
    }

    @Test
    fun forceAndMaintenanceIgnoreBackAndTouchOutside() {
        attach()
        backend.decision = decisionOf("force_update.json")
        launch()
        for (fixture in listOf("force_update.json", "maintenance.json")) {
            backend.emit(decisionOf(fixture))
            val d = dialog()
            d.onBackPressed()
            d.dispatchKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_BACK))
            d.dispatchKeyEvent(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_BACK))
            val outside = { action: Int -> android.view.MotionEvent.obtain(0, 0, action, -50f, -50f, 0) }
            d.dispatchTouchEvent(outside(android.view.MotionEvent.ACTION_DOWN))
            d.dispatchTouchEvent(outside(android.view.MotionEvent.ACTION_UP))
            assertTrue(d.isShowing)
            assertEquals(0, backend.dismissals + backend.stores + backend.links)
        }
    }

    @Test
    fun backPressLeavesTheForceScreenUp() {
        val engine = attach()
        backend.decision = decisionOf("maintenance.json")
        launch()
        val d = dialog()
        d.onBackPressed()
        assertTrue(d.isShowing)
        assertSame(d, engine.shownDialog)
    }

    @Test
    fun theScreenSurvivesRecreationAndIsRemovedWhenAnotherStatusArrives() {
        val engine = attach()
        backend.decision = decisionOf("force_update.json")
        val controller = launch()
        val first = dialog()
        controller.recreate()
        assertFalse(first.isShowing)
        val second = engine.shownDialog!!
        assertTrue(second.isShowing)
        assertNotSame(first, second)
        backend.emit(decisionOf("ok.json"))
        assertFalse(second.isShowing)
        assertNull(engine.shownDialog)
    }

    @Test
    fun finishingTheActivityDismissesTheDialogWithoutALeak() {
        val engine = attach()
        backend.decision = decisionOf("force_update.json")
        val controller = launch()
        val d = dialog()
        controller.pause().stop().destroy()
        assertFalse(d.isShowing)
        assertNull(engine.shownDialog)
        assertTrue(backend.errors.isEmpty())
    }

    @Test
    fun theDialogReturnsOnTheNextResumedActivity() {
        val engine = attach()
        backend.decision = decisionOf("force_update.json")
        val one = launch()
        one.pause()
        assertNull(engine.shownDialog)
        val two = Robolectric.buildActivity(Activity::class.java).setup()
        assertTrue(engine.shownDialog!!.isShowing)
        assertNotNull(two)
    }

    @Test
    fun softSecondaryAndBackBothRecordADismissal() {
        attach()
        backend.decision = decisionOf("soft_update.json")
        launch()
        val label = backend.decision.update!!.secondaryLabel!!
        val d = dialog()
        viewsOf(root()).filterIsInstance<Button>().first { it.text == label }.performClick()
        idle()
        assertEquals(1, backend.dismissals)
        assertFalse(d.isShowing)

        backend.emit(decisionOf("soft_update_new_key.json"))
        val again = dialog()
        assertTrue(again.isShowing)
        again.onBackPressed()
        idle()
        assertEquals(2, backend.dismissals)
        assertFalse(again.isShowing)
    }

    @Test
    fun aDismissedSoftUpdateIsNotShownAgainWhileTheSaveIsStillRunning() {
        attach()
        backend.decision = decisionOf("soft_update.json")
        val controller = launch()
        dialog().onBackPressed()
        idle()
        assertEquals(1, backend.dismissals)
        controller.pause()
        controller.resume()
        idle()
        assertNull("the decision has not changed yet, the dismissal is still being saved", engineShown())
        backend.emit(decisionOf("soft_update.json", shouldPrompt = false))
        backend.emit(decisionOf("soft_update_new_key.json"))
        assertNotNull(engineShown())
    }

    @Test
    fun anActivityThatHostsTheGateAfterItsResumeNeverGetsAPresenterDialog() {
        val engine = attach()
        backend.decision = decisionOf("force_update.json")
        val activity = Robolectric.buildActivity(Activity::class.java).create().start()
        activity.resume()
        VersionFloorPresenter.hostEntered(activity.get())
        activity.visible()
        idle()
        assertNull(engine.shownDialog)
        assertTrue(ShadowDialog.getShownDialogs().isEmpty())
    }

    @Test
    fun softPrimaryOpensTheStoreAndKeepsTheDialog() {
        attach()
        backend.decision = decisionOf("soft_update.json")
        launch()
        val label = backend.decision.update!!.primaryLabel!!
        viewsOf(root()).filterIsInstance<Button>().first { it.text == label }.performClick()
        assertEquals(1, backend.stores)
        assertTrue(dialog().isShowing)
    }

    @Test
    fun aSoftUpdateInsideItsIntervalShowsNothing() {
        val engine = attach()
        backend.decision = decisionOf("soft_update.json", shouldPrompt = false)
        launch()
        assertNull(engine.shownDialog)
    }

    @Test
    fun theForceScreenShowsTheUrlAsSelectableTextWhenTheStoreCannotOpen() {
        attach()
        backend.storeResult = false
        backend.decision = decisionOf("force_update.json")
        launch()
        val update = backend.decision.update!!
        val url = viewsOf(root()).filterIsInstance<TextView>().first { it.text.toString() == update.storeUrl }
        assertEquals(View.GONE, url.visibility)
        viewsOf(root()).filterIsInstance<Button>().single().performClick()
        assertEquals(View.VISIBLE, url.visibility)
        assertTrue(url.isTextSelectable)
        assertEquals(update.storeUrl, url.contentDescription)
        backend.storeResult = true
        viewsOf(root()).filterIsInstance<Button>().single().performClick()
        assertEquals(View.GONE, url.visibility)
        assertTrue(dialog().isShowing)
    }

    @Test
    fun maintenanceLinkButtonCallsTheAction() {
        attach()
        backend.decision = decisionOf("maintenance_with_link.json")
        launch()
        viewsOf(root()).filterIsInstance<Button>().single().performClick()
        assertEquals(1, backend.links)
    }

    @Test
    fun maintenanceWithoutALinkHasNoButtonAndShowsTheEndTimeWithoutAddedWords() {
        TimeZone.setDefault(TimeZone.getTimeZone("Europe/Istanbul"))
        RuntimeEnvironment.setQualifiers("+tr")
        attach()
        backend.decision = decisionOf("maintenance_hostile_link.json")
        launch()
        assertTrue(viewsOf(root()).filterIsInstance<Button>().isEmpty())
        val end = textsOf(root()).last()
        assertTrue(end, end.contains("15:00"))
        assertTrue(end, end.matches(Regex("[0-9.:/,\\s  -]+")))
    }

    @Test
    fun maintenancePollingRunsOnlyWhileTheScreenIsVisible() {
        attach()
        backend.ttl = 60
        backend.decision = decisionOf("maintenance.json")
        val controller = launch()
        scheduler.advanceTimeBy(59_000)
        scheduler.runCurrent()
        assertTrue(backend.checks.isEmpty())
        scheduler.advanceTimeBy(1_000)
        scheduler.runCurrent()
        assertEquals(listOf(true), backend.checks)
        scheduler.advanceTimeBy(60_000)
        scheduler.runCurrent()
        assertEquals(listOf(true, true), backend.checks)

        controller.pause()
        scheduler.advanceTimeBy(300_000)
        scheduler.runCurrent()
        assertEquals(2, backend.checks.size)

        controller.resume()
        idle()
        scheduler.advanceTimeBy(60_000)
        scheduler.runCurrent()
        assertEquals(3, backend.checks.size)
        backend.emit(decisionOf("ok.json"))
        scheduler.advanceTimeBy(300_000)
        scheduler.runCurrent()
        assertEquals(3, backend.checks.size)
    }

    @Test
    fun forceUpdateAndSoftUpdateNeverPoll() {
        val engine = attach()
        backend.decision = decisionOf("force_update.json")
        launch()
        scheduler.advanceTimeBy(600_000)
        scheduler.runCurrent()
        assertTrue(backend.checks.isEmpty())
        assertFalse(engine.polling)
    }

    @Test
    fun processStartLeavesTheCheckToTheCoreSdk() {
        attach()
        registry.handleLifecycleEvent(Lifecycle.Event.ON_CREATE)
        registry.handleLifecycleEvent(Lifecycle.Event.ON_START)
        registry.handleLifecycleEvent(Lifecycle.Event.ON_STOP)
        registry.handleLifecycleEvent(Lifecycle.Event.ON_START)
        scheduler.advanceUntilIdle()
        assertTrue(backend.checks.isEmpty())
    }

    @Test
    fun attachFromABackgroundThreadIsPostedToTheMainThreadAndNeverThrows() {
        var failure: Throwable? = null
        val t = Thread {
            try {
                VersionFloorPresenter.attach(app)
            } catch (e: Throwable) {
                failure = e
            }
        }
        t.start()
        t.join()
        assertNull(failure)
        assertFalse(VersionFloorPresenter.isAttachedForTesting())
        idle()
        assertTrue(VersionFloorPresenter.isAttachedForTesting())
    }

    @Test
    fun outsideTapOnTheSoftDialogKeepsItShowingAndRecordsNothing() {
        attach()
        backend.decision = decisionOf("soft_update.json")
        launch()
        val d = dialog()
        val outside = { action: Int -> android.view.MotionEvent.obtain(0, 0, action, -50f, -50f, 0) }
        d.dispatchTouchEvent(outside(android.view.MotionEvent.ACTION_DOWN))
        d.dispatchTouchEvent(outside(android.view.MotionEvent.ACTION_UP))
        assertTrue(d.isShowing)
        assertEquals(0, backend.dismissals)
    }

    @Test
    fun aSecondAttachDoesNothing() {
        attach()
        assertNull(VersionFloorPresenter.attach(app, VersionFloorUi(), backend, scope, registry))
        backend.decision = decisionOf("force_update.json")
        launch()
        assertEquals(1, ShadowDialog.getShownDialogs().size)
    }

    @Test
    fun anActivityHostingTheComposeGateIsSkipped() {
        val engine = attach()
        backend.decision = decisionOf("force_update.json")
        val activity = Robolectric.buildActivity(Activity::class.java).create().start()
        VersionFloorPresenter.hostEntered(activity.get())
        activity.resume().visible()
        idle()
        assertNull(engine.shownDialog)
        VersionFloorPresenter.hostLeft(activity.get())
        assertTrue(engine.shownDialog!!.isShowing)
        VersionFloorPresenter.hostEntered(activity.get())
        assertNull(engine.shownDialog)
    }

    @Test
    fun aCustomFactoryReplacesTheDefaultAndGetsTheDecisionAndActions() {
        var seen: Triple<Activity, Decision, VersionFloorActions>? = null
        val ui = VersionFloorUi.Builder().forceUpdate { activity, decision, actions ->
            seen = Triple(activity, decision, actions)
            TextView(activity).apply { text = "custom force" }
        }.build()
        attach(ui)
        backend.decision = decisionOf("force_update.json")
        val controller = launch()
        assertEquals(listOf("custom force"), textsOf(root()).filter { it.startsWith("custom") })
        assertFalse(textsOf(root()).contains(backend.decision.update!!.title))
        assertSame(controller.get(), seen!!.first)
        assertSame(backend.decision, seen!!.second)
        assertSame(backend.actions, seen!!.third)
        dialog().onBackPressed()
        assertTrue(dialog().isShowing)
    }

    @Test
    fun aThrowingFactoryFallsBackToTheDefaultScreen() {
        val ui = VersionFloorUi.Builder().maintenance { _, _, _ -> error("boom") }.build()
        attach(ui)
        backend.decision = decisionOf("maintenance.json")
        launch()
        assertTrue(textsOf(root()).contains(backend.decision.maintenance!!.title))
        assertEquals(1, backend.errors.size)
    }

    @Test
    fun aCustomSoftFactoryStillTreatsBackAsSecondary() {
        val ui = VersionFloorUi.Builder().softUpdate { activity, _, _ -> TextView(activity).apply { text = "custom soft" } }.build()
        attach(ui)
        backend.decision = decisionOf("soft_update.json")
        launch()
        assertTrue(textsOf(root()).contains("custom soft"))
        dialog().onBackPressed()
        idle()
        assertEquals(1, backend.dismissals)
    }

    @Test
    fun theThemeColorsComeFromTheHostThemeUnlessSet() {
        attach(VersionFloorUi.Builder().theme(VersionFloorTheme(accentColor = 0xFF123456.toInt(), onAccentColor = 0xFFFFFFFF.toInt())).build())
        backend.decision = decisionOf("force_update.json")
        launch()
        val title = viewsOf(root()).filterIsInstance<TextView>().first { it.text == backend.decision.update!!.title }
        val resolved = VersionFloorTheme().resolve(app)
        assertEquals(resolved.textColor, title.currentTextColor)
        val button = viewsOf(root()).filterIsInstance<Button>().single()
        assertEquals(0xFFFFFFFF.toInt(), button.currentTextColor)
    }

    @Test
    fun rightToLeftAndLargeFontsInflateWithAtLeast48dpTargets() {
        RuntimeEnvironment.setQualifiers("+ar-ldrtl")
        app.applicationInfo.flags = app.applicationInfo.flags or android.content.pm.ApplicationInfo.FLAG_SUPPORTS_RTL
        RuntimeEnvironment.setFontScale(2.0f)
        attach()
        backend.decision = decisionOf("soft_update.json")
        launch()
        val decor = root()
        assertEquals(View.LAYOUT_DIRECTION_RTL, decor.layoutDirection)
        val density = app.resources.displayMetrics.density
        val buttons = viewsOf(decor).filterIsInstance<Button>()
        assertEquals(2, buttons.size)
        assertTrue(buttons.all { it.minimumHeight >= (48 * density).toInt() })
        val title = viewsOf(decor).filterIsInstance<TextView>().first { it.text == backend.decision.update!!.title }
        val metrics = decor.resources.displayMetrics
        assertEquals(2.0f, decor.resources.configuration.fontScale, 0f)
        assertEquals(android.util.TypedValue.applyDimension(android.util.TypedValue.COMPLEX_UNIT_SP, 24f, metrics), title.textSize, 0.01f)
        assertTrue(viewsOf(decor).any { it is android.widget.ScrollView })
    }

    @Test
    fun theViewPresenterNeverWithholdsAnActivityWhenHoldIsOn() {
        val deps = Dependencies(
            transport = ScriptedTransport(),
            storage = MemoryStorage(),
            environment = TestEnvironment(),
            io = Dispatchers.Unconfined,
            poster = directPoster,
        )
        VersionFloor.configure(app, TEST_APP_KEY, VersionFloorOptions.Builder().holdUntilFirstDecision(true).autoCheck(false).build(), deps)
        VersionFloorPresenter.attach(app, VersionFloorUi(), VersionFloorBackend, scope, registry)
        val controller = Robolectric.buildActivity(Activity::class.java).create()
        val host = TextView(controller.get()).apply { text = "host content" }
        controller.get().setContentView(host)
        controller.start().resume().visible()
        assertTrue(VersionFloor.holdUntilFirstDecision())
        assertFalse(VersionFloor.firstResolved.value)
        assertEquals(View.VISIBLE, host.visibility)
        assertTrue(host.isAttachedToWindow)
        assertTrue(ShadowDialog.getShownDialogs().isEmpty())
    }

    @Test
    fun aDismissedSoftUpdateStaysHiddenUntilTheIntervalPassesAlsoAfterARestart() {
        val clock = FakeClock()
        val storage = MemoryStorage()
        fun configure() {
            val deps = Dependencies(
                clock = clock,
                transport = ScriptedTransport(fixture("soft_update.json"), fixture("soft_update.json")),
                storage = storage,
                environment = TestEnvironment(),
                io = Dispatchers.Unconfined,
                poster = directPoster,
            )
            VersionFloor.configure(app, TEST_APP_KEY, VersionFloorOptions.Builder().autoCheck(false).build(), deps)
        }
        configure()
        VersionFloorPresenter.attach(app, VersionFloorUi(), VersionFloorBackend, scope, registry)
        runBlocking { VersionFloor.check() }
        launch()
        val d = dialog()
        assertTrue(d.isShowing)
        val label = VersionFloor.decision.value.update!!.secondaryLabel!!
        viewsOf(d.window!!.decorView).filterIsInstance<Button>().first { it.text == label }.performClick()
        idle()
        assertFalse(VersionFloor.decision.value.shouldPrompt)

        VersionFloor.resetForTesting()
        configure()
        clock.now += 700_000
        assertFalse(runBlocking { VersionFloor.check() }.shouldPrompt)
        clock.now += 86_400_000
        assertTrue(runBlocking { VersionFloor.check() }.shouldPrompt)
    }

    @Test
    fun aPlayUrlOpensThroughMarketWhenAHandlerExists() {
        shadowOf(app).checkActivities(true)
        resolve("market://details?id=com.example.app")
        resolve("https://play.google.com/store/apps/details?id=com.example.app")
        assertTrue(AndroidUrlOpener(app).open("https://play.google.com/store/apps/details?id=com.example.app&hl=tr"))
        assertEquals(Uri.parse("market://details?id=com.example.app"), shadowOf(app).nextStartedActivity.data)
    }

    @Test
    fun aPlayUrlFallsBackToHttpsWithoutAMarketHandler() {
        shadowOf(app).checkActivities(true)
        resolve("https://play.google.com/store/apps/details?id=com.example.app")
        assertTrue(AndroidUrlOpener(app).open("https://play.google.com/store/apps/details?id=com.example.app"))
        assertEquals(Uri.parse("https://play.google.com/store/apps/details?id=com.example.app"), shadowOf(app).nextStartedActivity.data)
    }

    @Test
    fun otherUrlsOpenAsGivenAndNoHandlerReturnsFalse() {
        shadowOf(app).checkActivities(true)
        resolve("https://example.com/store")
        assertTrue(AndroidUrlOpener(app).open("https://example.com/store"))
        assertEquals(Uri.parse("https://example.com/store"), shadowOf(app).nextStartedActivity.data)
        assertFalse(AndroidUrlOpener(app).open("https://play.google.com/store/apps/details?id=com.example.app"))
        assertFalse(AndroidUrlOpener(app).open("https://other.example.com/"))
        assertNull(shadowOf(app).nextStartedActivity)
    }

    private fun resolve(url: String) {
        val info = ResolveInfo().apply {
            activityInfo = ActivityInfo().apply {
                packageName = "com.example.handler"
                name = "Handler"
            }
        }
        shadowOf(app.packageManager).addResolveInfoForIntent(Intent(Intent.ACTION_VIEW, Uri.parse(url)), info)
    }
}
