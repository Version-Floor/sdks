package com.versionfloor.compose

import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.pressKey
import androidx.compose.foundation.text.BasicText
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.click
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.compose.ui.unit.dp
import com.versionfloor.Decision
import com.versionfloor.DecisionSource
import com.versionfloor.DecisionStatus
import com.versionfloor.MaintenanceInfo
import com.versionfloor.MaintenanceLink
import com.versionfloor.UpdateInfo
import com.versionfloor.VersionFloorInternalApi
import com.versionfloor.ui.VersionFloorActions
import com.versionfloor.ui.VersionFloorPresenter
import com.versionfloor.ui.VersionFloorTheme
import java.io.File
import java.time.Instant
import kotlinx.coroutines.flow.MutableStateFlow
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

private val contractDir = File(System.getProperty("versionfloor.contract.dir") ?: error("versionfloor.contract.dir is not set"))

private fun fixtureDecision(name: String, shouldPrompt: Boolean = true): Decision {
    val json = JSONObject(File(contractDir, "fixtures/responses/$name").readText())
    val status = when (json.getString("status")) {
        "force_update" -> DecisionStatus.FORCE_UPDATE
        "soft_update" -> DecisionStatus.SOFT_UPDATE
        "maintenance" -> DecisionStatus.MAINTENANCE
        else -> DecisionStatus.OK
    }
    val update = json.optJSONObject("update")?.let {
        UpdateInfo(
            it.getString("store_url"), it.getString("title"), it.getString("message"), if (it.isNull("latest_version")) null else it.getString("latest_version"),
            if (it.isNull("primary_label")) null else it.getString("primary_label"), if (it.isNull("secondary_label")) null else it.getString("secondary_label"),
            if (it.isNull("reprompt_after_seconds")) null else it.getLong("reprompt_after_seconds"),
        )
    }
    val maintenance = json.optJSONObject("maintenance")?.let {
        val link = it.optJSONObject("link")?.let { l -> MaintenanceLink(l.getString("label"), l.getString("url")) }
        MaintenanceInfo(
            it.getString("title"), it.getString("message"),
            it.optString("ends_at").takeIf { t -> t.isNotEmpty() && t != "null" }?.let { t -> Instant.parse(t).toEpochMilli() }, link,
        )
    }
    return Decision(status, DecisionSource.NETWORK, shouldPrompt && status != DecisionStatus.OK, update, maintenance, 1L, null, 1L)
}

private class FakeSource(initial: Decision = Decision.FALLBACK, override var holdUntilFirstDecision: Boolean = false) : GateSource {
    override val decision = MutableStateFlow(initial)
    override val firstResolved = MutableStateFlow(false)
    val checks = mutableListOf<Boolean>()
    var dismissals = 0
    var stores = 0
    var storeResult = true
    var links = 0
    var ttl: Long? = 60

    override val actions = object : VersionFloorActions {
        override fun openStore(): Boolean {
            stores++
            return storeResult
        }

        override fun dismissSoftUpdate() {
            dismissals++
        }

        override fun openMaintenanceLink(): Boolean {
            links++
            return true
        }
    }

    override fun cacheTtlSeconds(): Long? = ttl

    override suspend fun check(force: Boolean) {
        checks += force
    }
}

@OptIn(VersionFloorInternalApi::class, androidx.compose.ui.test.ExperimentalTestApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class GateTest {
    @get:Rule
    val rule = createAndroidComposeRule<ComponentActivity>()

    private fun gate(
        source: GateSource,
        force: VersionFloorSlot? = null,
        soft: VersionFloorSlot? = null,
        maintenance: VersionFloorSlot? = null,
        host: @Composable () -> Unit = { BasicText("host content") },
    ) = rule.setContent {
        VersionFloorGate(source, Modifier, VersionFloorTheme(), force, soft, maintenance, host)
    }

    @Test
    fun theHostContentShowsAtOnceByDefault() {
        gate(FakeSource())
        rule.onNodeWithText("host content").assertIsDisplayed()
        rule.onNodeWithTag(HOLD_TAG).assertDoesNotExist()
    }

    @Test
    fun forceUpdateShowsItsDefaultScreenFromTheFixtureTexts() {
        val d = fixtureDecision("force_update.json")
        gate(FakeSource(d))
        val u = d.update!!
        rule.onNodeWithText(u.title).assertIsDisplayed()
        rule.onNodeWithText(u.message).assertIsDisplayed()
        rule.onNodeWithText(u.primaryLabel ?: u.title).assertIsDisplayed()
    }

    @Test
    fun forceUpdatePrimaryOpensTheStoreAndShowsTheUrlWhenNothingOpens() {
        val source = FakeSource(fixtureDecision("force_update.json"))
        source.storeResult = false
        gate(source)
        val u = source.decision.value.update!!
        rule.onNodeWithText(u.storeUrl).assertDoesNotExist()
        rule.onNodeWithText(u.primaryLabel ?: u.title).performClick()
        assertEquals(1, source.stores)
        rule.onNodeWithText(u.storeUrl).assertIsDisplayed()
        source.storeResult = true
        rule.onNodeWithText(u.primaryLabel ?: u.title).performClick()
        rule.onNodeWithText(u.storeUrl).assertDoesNotExist()
    }

    @Test
    fun maintenanceShowsTextEndTimeAndLink() {
        val d = fixtureDecision("maintenance_with_link.json")
        val source = FakeSource(d)
        gate(source)
        val m = d.maintenance!!
        rule.onNodeWithText(m.title).assertIsDisplayed()
        rule.onNodeWithText(m.message).assertIsDisplayed()
        rule.onNodeWithText(formatEnd(rule.activity, m.endsAt!!)).assertIsDisplayed()
        rule.onNodeWithText(m.link!!.label).performClick()
        assertEquals(1, source.links)
    }

    @Test
    fun softUpdateShowsPrimaryAndSecondaryAndBackActsAsSecondary() {
        val d = fixtureDecision("soft_update.json")
        val source = FakeSource(d)
        gate(source)
        val u = d.update!!
        rule.onNodeWithText(u.title).assertIsDisplayed()
        rule.onNodeWithText(u.primaryLabel!!).performClick()
        assertEquals(1, source.stores)
        rule.onNodeWithText(u.secondaryLabel!!).performClick()
        assertEquals(1, source.dismissals)
        rule.activityRule.scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }
        rule.waitForIdle()
        assertEquals(2, source.dismissals)
    }

    @Test
    fun aSoftUpdateInsideItsIntervalShowsNothing() {
        gate(FakeSource(fixtureDecision("soft_update.json", shouldPrompt = false)))
        rule.onNodeWithText("Update available").assertDoesNotExist()
        rule.onNodeWithText("host content").assertIsDisplayed()
    }

    @Test
    fun backDoesNotLeaveTheBlockingScreens() {
        val source = FakeSource(fixtureDecision("force_update.json"))
        gate(source)
        rule.activityRule.scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }
        rule.waitForIdle()
        rule.onNodeWithText(source.decision.value.update!!.title).assertIsDisplayed()
        assertEquals(0, source.dismissals)
    }

    @Test
    fun forceUpdateIsACardOnADimmedScrimThatIgnoresTaps() = checkCardIgnoresTaps("force_update.json")

    @Test
    fun maintenanceIsACardOnADimmedScrimThatIgnoresTaps() = checkCardIgnoresTaps("maintenance.json")

    @Test
    fun softUpdateScrimTapDoesNothing() {
        val source = FakeSource(fixtureDecision("soft_update.json"))
        gate(source)
        val title = source.decision.value.update!!.title
        rule.onNodeWithTag(SCRIM_TAG).performTouchInput { click(androidx.compose.ui.geometry.Offset(2f, 2f)) }
        rule.waitForIdle()
        rule.onNodeWithText(title).assertIsDisplayed()
        assertEquals(0, source.dismissals)
    }

    private fun checkCardIgnoresTaps(fixture: String) {
        run {
            val source = FakeSource(fixtureDecision(fixture))
            gate(source)
            val title = source.decision.value.let { it.update?.title ?: it.maintenance!!.title }
            rule.onNodeWithTag(SCRIM_TAG).assertIsDisplayed()
            val card = rule.onNodeWithText(title).getUnclippedBoundsInRoot()
            val scrim = rule.onNodeWithTag(SCRIM_TAG).getUnclippedBoundsInRoot()
            assertTrue(card.right - card.left <= 400.dp && card.right - card.left < scrim.right - scrim.left)
            rule.onNodeWithTag(SCRIM_TAG).performTouchInput { click(androidx.compose.ui.geometry.Offset(2f, 2f)) }
            rule.waitForIdle()
            rule.onNodeWithText(title).assertIsDisplayed()
            assertEquals(0, source.dismissals + source.stores + source.links)
            rule.activityRule.scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }
            rule.waitForIdle()
            rule.onNodeWithText(title).assertIsDisplayed()
            assertEquals(0, source.dismissals)
        }
    }

    @Test
    fun theScreenGoesAwayWhenALaterCheckReturnsAnotherStatus() {
        val source = FakeSource(fixtureDecision("force_update.json"))
        gate(source)
        val title = source.decision.value.update!!.title
        rule.onNodeWithText(title).assertIsDisplayed()
        source.decision.value = fixtureDecision("ok.json")
        rule.waitForIdle()
        rule.onNodeWithText(title).assertDoesNotExist()
        rule.onNodeWithText("host content").assertIsDisplayed()
    }

    @Test
    fun slotsReplaceTheDefaultsAndReceiveTheDecisionAndActions() {
        val received = mutableMapOf<String, Pair<Decision, VersionFloorActions>>()
        val source = FakeSource(fixtureDecision("force_update.json"))
        gate(
            source,
            force = { d, a -> received["force"] = d to a; BasicText("custom force") },
            soft = { d, a -> received["soft"] = d to a; BasicText("custom soft") },
            maintenance = { d, a -> received["maintenance"] = d to a; BasicText("custom maintenance") },
        )
        rule.onNodeWithText("custom force").assertIsDisplayed()
        rule.onNodeWithText(source.decision.value.update!!.title).assertDoesNotExist()
        assertSame(source.decision.value, received["force"]!!.first)
        assertSame(source.actions, received["force"]!!.second)

        source.decision.value = fixtureDecision("maintenance.json")
        rule.onNodeWithText("custom maintenance").assertIsDisplayed()
        assertSame(source.decision.value, received["maintenance"]!!.first)

        source.decision.value = fixtureDecision("soft_update.json")
        rule.onNodeWithText("custom soft").assertIsDisplayed()
        assertSame(source.actions, received["soft"]!!.second)
    }

    @Test
    fun holdWithholdsTheContentUntilTheFirstResolution() {
        val source = FakeSource(holdUntilFirstDecision = true)
        rule.mainClock.autoAdvance = false
        gate(source)
        rule.mainClock.advanceTimeByFrame()
        rule.onNodeWithTag(HOLD_TAG).assertIsDisplayed()
        rule.onNodeWithText("host content").assertDoesNotExist()
        rule.mainClock.advanceTimeBy(1_000)
        rule.onNodeWithTag(HOLD_TAG).assertIsDisplayed()
        source.firstResolved.value = true
        rule.mainClock.advanceTimeByFrame()
        rule.mainClock.advanceTimeByFrame()
        rule.onNodeWithText("host content").assertIsDisplayed()
        rule.onNodeWithTag(HOLD_TAG).assertDoesNotExist()
    }

    @Test
    fun holdProceedsAfterTwoSecondsWhenNothingArrived() {
        val source = FakeSource(holdUntilFirstDecision = true)
        rule.mainClock.autoAdvance = false
        gate(source)
        rule.mainClock.advanceTimeBy(1_900)
        rule.onNodeWithTag(HOLD_TAG).assertIsDisplayed()
        rule.mainClock.advanceTimeBy(200)
        rule.mainClock.advanceTimeByFrame()
        rule.onNodeWithText("host content").assertIsDisplayed()
        rule.onNodeWithTag(HOLD_TAG).assertDoesNotExist()
    }

    @Test
    fun holdIsReleasedByABlockingDecisionAndSkippedWhenAlreadyResolved() {
        val source = FakeSource(holdUntilFirstDecision = true)
        rule.mainClock.autoAdvance = false
        gate(source)
        rule.mainClock.advanceTimeByFrame()
        source.decision.value = fixtureDecision("force_update.json")
        rule.mainClock.advanceTimeByFrame()
        rule.mainClock.advanceTimeByFrame()
        rule.onNodeWithText(source.decision.value.update!!.title).assertIsDisplayed()
        rule.onNodeWithTag(HOLD_TAG).assertDoesNotExist()
    }

    @Test
    fun maintenancePollingRunsWhileTheScreenIsVisible() {
        val source = FakeSource(fixtureDecision("maintenance.json"))
        rule.mainClock.autoAdvance = false
        gate(source)
        rule.mainClock.advanceTimeBy(59_000)
        assertTrue(source.checks.isEmpty())
        rule.mainClock.advanceTimeBy(1_000)
        assertEquals(listOf(true), source.checks)
        rule.mainClock.advanceTimeBy(60_000)
        assertEquals(listOf(true, true), source.checks)
        source.decision.value = fixtureDecision("ok.json")
        rule.mainClock.advanceTimeByFrame()
        rule.mainClock.advanceTimeBy(300_000)
        assertEquals(2, source.checks.size)
    }

    @Test
    fun forceAndSoftNeverPoll() {
        val source = FakeSource(fixtureDecision("force_update.json"))
        rule.mainClock.autoAdvance = false
        gate(source)
        rule.mainClock.advanceTimeBy(600_000)
        assertTrue(source.checks.isEmpty())
    }

    @Test
    fun aHostFieldLosesFocusAndKeysAreNotTypedIntoItWhenAForceUpdateArrives() {
        val source = FakeSource()
        val text = mutableStateOf("")
        val requester = FocusRequester()
        var focused = false
        gate(source) {
            BasicTextField(
                text.value, { text.value = it },
                Modifier.focusRequester(requester).onFocusChanged { focused = it.isFocused },
            )
        }
        rule.runOnIdle { requester.requestFocus() }
        rule.waitForIdle()
        assertTrue(focused)
        source.decision.value = fixtureDecision("force_update.json")
        rule.waitForIdle()
        assertFalse(focused)
        rule.onRoot().performKeyInput { pressKey(Key.A) }
        rule.waitForIdle()
        assertEquals("", text.value)
    }

    @Test
    fun tabAndEnterNeverReachAHostButtonBehindABlockingScreen() {
        var hostClicks = 0
        val source = FakeSource(fixtureDecision("force_update.json"))
        gate(source) { Box(Modifier.testTag("host_button").clickable { hostClicks++ }) { BasicText("host button") } }
        rule.waitForIdle()
        repeat(3) {
            rule.onRoot().performKeyInput { pressKey(Key.Tab) }
            rule.onRoot().performKeyInput { pressKey(Key.Enter) }
        }
        rule.waitForIdle()
        assertEquals(0, hostClicks)
    }

    @Test
    fun tabAndEnterNeverReachLazyHostItemsWhenTheScreenIsThereFromTheFirstFrame() {
        var hostClicks = 0
        val source = FakeSource(fixtureDecision("force_update.json"))
        gate(source) {
            androidx.compose.foundation.lazy.LazyColumn {
                items(3) { i -> Box(Modifier.testTag("item$i").clickable { hostClicks++ }) { BasicText("item $i") } }
            }
        }
        rule.waitForIdle()
        repeat(6) {
            rule.onRoot().performKeyInput { pressKey(Key.Tab) }
            rule.onRoot().performKeyInput { pressKey(Key.Enter) }
        }
        rule.waitForIdle()
        assertEquals(0, hostClicks)
    }

    @Test
    @Config(qualifiers = "w240dp-h160dp")
    fun aTallCardScrollsByDragAtLargeFontScaleAndItsPrimaryButtonIsReachable() {
        val source = FakeSource(fixtureDecision("force_update.json"))
        rule.setContent {
            val density = androidx.compose.ui.platform.LocalDensity.current
            androidx.compose.runtime.CompositionLocalProvider(
                androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(density.density, 2f),
            ) {
                VersionFloorGate(source, Modifier, VersionFloorTheme(), null, null, null) { BasicText("host content") }
            }
        }
        val label = source.decision.value.update!!.let { it.primaryLabel ?: it.title }
        val button = androidx.compose.ui.test.hasText(label) and androidx.compose.ui.test.hasClickAction()
        rule.onNodeWithTag(SCRIM_TAG).performTouchInput {
            swipe(androidx.compose.ui.geometry.Offset(centerX, height * 0.8f), androidx.compose.ui.geometry.Offset(centerX, height * 0.2f))
        }
        rule.waitForIdle()
        rule.onNode(button).assertIsDisplayed().performTouchInput { click() }
        rule.waitForIdle()
        assertEquals(1, source.stores)
        rule.onNodeWithTag(SCRIM_TAG).performTouchInput { click(androidx.compose.ui.geometry.Offset(2f, 2f)) }
        rule.waitForIdle()
        assertEquals(1, source.stores)
        assertEquals(0, source.dismissals)
    }

    @Test
    fun aDragOnTheScrimDoesNotReachAnOuterDraggableWhenTheGateIsNotAtTheRoot() {
        var dragged = 0f
        val source = FakeSource(fixtureDecision("force_update.json"))
        rule.setContent {
            Box(
                Modifier.fillMaxSize().draggable(
                    androidx.compose.foundation.gestures.rememberDraggableState { dragged += it },
                    androidx.compose.foundation.gestures.Orientation.Vertical,
                ),
            ) { VersionFloorGate(source, Modifier, VersionFloorTheme(), null, null, null) { BasicText("host content") } }
        }
        rule.onNodeWithTag(SCRIM_TAG).performTouchInput {
            swipe(androidx.compose.ui.geometry.Offset(4f, height * 0.1f), androidx.compose.ui.geometry.Offset(4f, height * 0.6f))
        }
        rule.waitForIdle()
        assertEquals(0f, dragged, 0f)
    }

    @Test
    fun theGateBackHandlerBeatsAHostBackHandlerForForceUpdate() {
        var hostBacks = 0
        val source = FakeSource(fixtureDecision("force_update.json"))
        gate(source) { BackHandler(true) { hostBacks++ } }
        rule.activityRule.scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }
        rule.waitForIdle()
        assertEquals(0, hostBacks)
        assertEquals(0, source.dismissals)
    }

    @Test
    fun backActsAsTheSecondaryActionOfASoftUpdateEvenWithAHostBackHandler() {
        var hostBacks = 0
        val source = FakeSource(fixtureDecision("soft_update.json"))
        gate(source) { BackHandler(true) { hostBacks++ } }
        rule.activityRule.scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }
        rule.waitForIdle()
        assertEquals(0, hostBacks)
        assertEquals(1, source.dismissals)
    }

    @Test
    fun aForceUpdateArrivingLaterStillTakesBackFromTheHost() {
        var hostBacks = 0
        val source = FakeSource()
        gate(source) { BackHandler(true) { hostBacks++ } }
        source.decision.value = fixtureDecision("force_update.json")
        rule.waitForIdle()
        rule.activityRule.scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }
        rule.waitForIdle()
        assertEquals(0, hostBacks)
    }

    @Test
    fun theHostingActivityIsSkippedByThePresenterWhileTheGateIsComposed() {
        val source = FakeSource()
        val flag = androidx.compose.runtime.mutableStateOf(true)
        rule.setContent {
            if (flag.value) VersionFloorGate(source, Modifier, VersionFloorTheme(), null, null, null) { BasicText("host content") }
        }
        rule.waitForIdle()
        assertTrue(VersionFloorPresenter.isHost(rule.activity))
        flag.value = false
        rule.waitForIdle()
        assertFalse(VersionFloorPresenter.isHost(rule.activity))
    }

    @Test
    fun rememberVersionFloorDecisionStartsAsTheFallback() {
        var seen: Decision? = null
        rule.setContent { seen = rememberVersionFloorDecision().value }
        rule.waitForIdle()
        assertEquals(DecisionStatus.OK, seen!!.status)
        assertEquals(DecisionSource.FALLBACK, seen!!.source)
    }
}

