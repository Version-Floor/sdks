package com.versionfloor.compose

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.foundation.focusGroup
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import com.versionfloor.Decision
import com.versionfloor.DecisionStatus
import com.versionfloor.VersionFloorInternalApi
import com.versionfloor.ui.VersionFloorActions
import com.versionfloor.ui.VersionFloorPresenter
import com.versionfloor.ui.VersionFloorTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import com.versionfloor.VersionFloor as Sdk

/** A slot that replaces the default screen of one state. */
public typealias VersionFloorSlot = @Composable (decision: Decision, actions: VersionFloorActions) -> Unit

private const val HOLD_CAP_MS = 2_000L

/** Test tag of the empty box shown while `holdUntilFirstDecision` withholds the content. */
internal const val HOLD_TAG: String = "vf_hold"

/** The current decision as Compose state. */
@Composable
public fun rememberVersionFloorDecision(): State<Decision> = Sdk.decision.collectAsState()

/**
 * Wraps the app [content] and draws the force update, maintenance and soft update screens over it.
 * With `holdUntilFirstDecision` the content waits for the first resolution or 2 seconds.
 */
@Composable
public fun VersionFloor(
    modifier: Modifier = Modifier,
    theme: VersionFloorTheme = VersionFloorTheme(),
    forceUpdate: VersionFloorSlot? = null,
    softUpdate: VersionFloorSlot? = null,
    maintenance: VersionFloorSlot? = null,
    content: @Composable () -> Unit,
) {
    VersionFloorGate(SdkGateSource, modifier, theme, forceUpdate, softUpdate, maintenance, content)
}

@OptIn(VersionFloorInternalApi::class, androidx.compose.ui.ExperimentalComposeUiApi::class)
@Composable
internal fun VersionFloorGate(
    source: GateSource,
    modifier: Modifier,
    theme: VersionFloorTheme,
    forceUpdate: VersionFloorSlot?,
    softUpdate: VersionFloorSlot?,
    maintenance: VersionFloorSlot?,
    content: @Composable () -> Unit,
) {
    val context = LocalContext.current
    val resolved = remember(theme, context, LocalConfiguration.current) { theme.resolve(context) }
    val actions = source.actions
    val decision by source.decision.collectAsState()

    context.findActivity()?.let { activity ->
        DisposableEffect(activity) {
            VersionFloorPresenter.hostEntered(activity)
            onDispose { VersionFloorPresenter.hostLeft(activity) }
        }
    }
    var holding by remember { mutableStateOf(source.holdUntilFirstDecision && !source.firstResolved.value) }
    if (holding) {
        LaunchedEffect(Unit) {
            withTimeoutOrNull(HOLD_CAP_MS) {
                combine(source.firstResolved, source.decision) { resolvedOnce, d ->
                    resolvedOnce || d.status != DecisionStatus.OK
                }.first { it }
            }
            holding = false
        }
    }

    val forceVisible = decision.status == DecisionStatus.FORCE_UPDATE && decision.update != null
    val maintenanceVisible = decision.status == DecisionStatus.MAINTENANCE && decision.maintenance != null
    val softVisible = decision.status == DecisionStatus.SOFT_UPDATE && decision.shouldPrompt && decision.update != null
    val modal = forceVisible || maintenanceVisible || softVisible

    val lifecycle = LocalLifecycleOwner.current.lifecycle
    var resumed by remember { mutableStateOf(lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) }
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) resumed = true
            if (event == Lifecycle.Event.ON_PAUSE) resumed = false
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    val polling = maintenanceVisible && resumed && !holding
    LaunchedEffect(polling) {
        while (polling) {
            val ttl = source.cacheTtlSeconds() ?: break
            if (ttl <= 0) break
            delay(ttl * 1000)
            source.check(true)
        }
    }

    val focus = LocalFocusManager.current
    val keyboard = LocalSoftwareKeyboardController.current
    val dialogFocus = remember { FocusRequester() }
    LaunchedEffect(modal && !holding) {
        if (modal && !holding) {
            focus.clearFocus(force = true)
            keyboard?.hide()
            runCatching { dialogFocus.requestFocus() }
        }
    }

    if (holding) {
        Box(modifier.fillMaxSize().background(Color(resolved.backgroundColor)).testTag(HOLD_TAG))
        return
    }
    Box(modifier.fillMaxSize()) {
        // The group with a cancelled `enter` also stops lazy lists and first-frame focus entry.
        val blockContent = if (modal) {
            Modifier.clearAndSetSemantics {}
                .focusProperties { canFocus = false; enter = { FocusRequester.Cancel } }
                .focusGroup()
        } else {
            Modifier
        }
        Box(Modifier.fillMaxSize().then(blockContent)) { content() }
        // Composed after the content so it is the newest back callback; re-added when `modal` flips.
        key(modal) {
            BackHandler(enabled = modal) {
                if (softVisible) actions.dismissSoftUpdate()
            }
        }
        if (modal) {
            Box(Modifier.fillMaxSize().absorbGestures())
            val update = decision.update
            val info = decision.maintenance
            Box(
                Modifier.fillMaxSize()
                    .focusRequester(dialogFocus)
                    .focusProperties { exit = { FocusRequester.Cancel } }
                    .focusGroup(),
            ) {
                when {
                    forceVisible -> Screen(forceUpdate, decision, actions, resolved.backgroundColor) {
                        ForceUpdateScreen(update!!, actions, resolved)
                    }
                    maintenanceVisible -> Screen(maintenance, decision, actions, resolved.backgroundColor) {
                        MaintenanceScreen(info!!, actions, resolved)
                    }
                    else -> if (softUpdate != null) {
                        SoftScrim { softUpdate(decision, actions) }
                    } else {
                        SoftUpdateScreen(update!!, actions, resolved)
                    }
                }
            }
        }
    }
}

@Composable
private fun Screen(
    slot: VersionFloorSlot?,
    decision: Decision,
    actions: VersionFloorActions,
    background: Int,
    default: @Composable () -> Unit,
) {
    if (slot == null) {
        default()
    } else {
        Box(Modifier.fillMaxSize().background(Color(background))) { slot(decision, actions) }
    }
}

private tailrec fun Context.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}
