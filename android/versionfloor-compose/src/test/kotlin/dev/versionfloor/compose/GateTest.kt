package dev.versionfloor.compose

import androidx.activity.ComponentActivity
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
import androidx.compose.ui.unit.dp
import dev.versionfloor.Decision
import dev.versionfloor.DecisionSource
import dev.versionfloor.DecisionStatus
import dev.versionfloor.MaintenanceInfo
import dev.versionfloor.MaintenanceLink
import dev.versionfloor.UpdateInfo
import dev.versionfloor.VersionFloorInternalApi
import dev.versionfloor.ui.VersionFloorActions
import dev.versionfloor.ui.VersionFloorPresenter
import dev.versionfloor.ui.VersionFloorTheme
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
    var processStart: Runnable? = null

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

    var replayOnRegister = false

    override fun onProcessStart(block: Runnable): () -> Unit {
        processStart = block
        if (replayOnRegister) block.run()
        return { processStart = null }
    }
}

@OptIn(VersionFloorInternalApi::class)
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
    ) = rule.setContent {
        VersionFloorGate(source, Modifier, VersionFloorTheme(), force, soft, maintenance) { BasicText("host content") }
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
    fun processStartTriggersACheck() {
        val source = FakeSource()
        gate(source)
        rule.waitForIdle()
        source.processStart!!.run()
        rule.waitForIdle()
        assertEquals(listOf(false), source.checks)
    }

    @Test
    fun aReplayedInitialStartDoesNotTriggerACheck() {
        val source = FakeSource().apply { replayOnRegister = true }
        gate(source)
        rule.waitForIdle()
        assertTrue(source.checks.isEmpty())
        source.processStart!!.run()
        rule.waitForIdle()
        assertEquals(listOf(false), source.checks)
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

