package dev.versionfloor.ui

import android.annotation.SuppressLint
import android.app.Activity
import android.app.Application
import android.app.Dialog
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import dev.versionfloor.Decision
import dev.versionfloor.DecisionListener
import dev.versionfloor.DecisionStatus
import dev.versionfloor.ListenerHandle
import dev.versionfloor.VersionFloor
import dev.versionfloor.VersionFloorInternalApi
import java.util.Collections
import java.util.WeakHashMap
import kotlin.coroutines.CoroutineContext
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/** Turns the View-based default UI on. Without [attach] the SDK stays headless. */
public object VersionFloorPresenter {
    private val lock = Any()
    // The engine drops its activity references on pause and destroy.
    @SuppressLint("StaticFieldLeak")
    private var engine: PresenterEngine? = null
    private val hosts: MutableSet<Activity> = Collections.newSetFromMap(WeakHashMap())

    /**
     * Shows the state screens on the resumed activity. Call once, from `Application.onCreate` after
     * `VersionFloor.configure`. A second call does nothing.
     */
    @JvmStatic
    @JvmOverloads
    public fun attach(application: Application, ui: VersionFloorUi = VersionFloorUi()) {
        attach(application, ui, VersionFloorBackend, mainScope(), ProcessLifecycleOwner.get().lifecycle)
    }

    /** An activity that hosts its own screens (the Compose gate) is skipped by the presenter. */
    @VersionFloorInternalApi
    @JvmStatic
    public fun hostEntered(activity: Activity) {
        synchronized(lock) { hosts.add(activity) }
        engine?.refresh()
    }

    /** Undoes [hostEntered]. */
    @VersionFloorInternalApi
    @JvmStatic
    public fun hostLeft(activity: Activity) {
        synchronized(lock) { hosts.remove(activity) }
        engine?.refresh()
    }

    internal fun isHostInternal(activity: Activity): Boolean = synchronized(lock) { activity in hosts }

    /** Calls [block] on every process `ON_START`, for the Compose gate. Main thread only. */
    @VersionFloorInternalApi
    @JvmStatic
    public fun onProcessStart(block: Runnable): ListenerHandle {
        val lifecycle = ProcessLifecycleOwner.get().lifecycle
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_START) block.run() }
        lifecycle.addObserver(observer)
        return ListenerHandle { lifecycle.removeObserver(observer) }
    }

    /** True while [activity] hosts a Compose gate. */
    @VersionFloorInternalApi
    @JvmStatic
    public fun isHost(activity: Activity): Boolean = isHostInternal(activity)

    internal fun attach(
        application: Application,
        ui: VersionFloorUi,
        backend: PresenterBackend,
        scope: CoroutineScope,
        lifecycle: Lifecycle,
    ): PresenterEngine? {
        val created = synchronized(lock) {
            if (engine != null) return null
            PresenterEngine(application, ui, backend, scope).also { engine = it }
        }
        created.start(lifecycle)
        return created
    }

    internal fun detachForTesting() {
        val old = synchronized(lock) { engine.also { engine = null; hosts.clear() } }
        old?.stop()
    }

    private fun mainScope(): CoroutineScope =
        CoroutineScope(SupervisorJob() + HandlerDispatcher(Handler(Looper.getMainLooper())))
}

/** The parts of the SDK the presenter reads; a fake in tests. */
internal interface PresenterBackend {
    val decision: Decision
    val actions: VersionFloorActions

    fun addListener(listener: DecisionListener): ListenerHandle

    suspend fun check(force: Boolean): Decision

    fun cacheTtlSeconds(): Long?

    fun report(error: Throwable)
}

@OptIn(VersionFloorInternalApi::class)
internal object VersionFloorBackend : PresenterBackend {
    override val decision: Decision get() = VersionFloor.decision.value
    override val actions: VersionFloorActions = DefaultVersionFloorActions

    override fun addListener(listener: DecisionListener): ListenerHandle = VersionFloor.addDecisionListener(listener)

    override suspend fun check(force: Boolean): Decision = VersionFloor.check(force)

    override fun cacheTtlSeconds(): Long? = VersionFloor.cacheTtlSeconds()

    override fun report(error: Throwable) = VersionFloor.report(error)
}

private class HandlerDispatcher(private val handler: Handler) : CoroutineDispatcher() {
    override fun isDispatchNeeded(context: CoroutineContext): Boolean = Looper.myLooper() !== handler.looper

    override fun dispatch(context: CoroutineContext, block: Runnable) {
        handler.post(block)
    }
}

private class Shown(val kind: ScreenKind, val activity: Activity, val dialog: Dialog, val decision: Decision)

/** Shows one dialog on the resumed activity for the current decision. Main thread only. */
internal class PresenterEngine(
    private val app: Application,
    private val ui: VersionFloorUi,
    private val backend: PresenterBackend,
    private val scope: CoroutineScope,
) : Application.ActivityLifecycleCallbacks, LifecycleEventObserver {
    private var resumed: Activity? = null
    private var settled: Activity? = null
    private var dismissedLocally: Decision? = null
    private var shown: Shown? = null
    private var pollJob: Job? = null
    private val decision: Decision get() = backend.decision
    private var handle: ListenerHandle? = null
    private var lifecycle: Lifecycle? = null

    val shownDialog: Dialog? get() = shown?.dialog
    val polling: Boolean get() = pollJob?.isActive == true

    fun start(lifecycle: Lifecycle) {
        this.lifecycle = lifecycle
        app.registerActivityLifecycleCallbacks(this)
        handle = backend.addListener { refresh() }
        lifecycle.addObserver(this)
    }

    fun stop() {
        app.unregisterActivityLifecycleCallbacks(this)
        handle?.remove()
        lifecycle?.removeObserver(this)
        pollJob?.cancel()
        dismissShown()
    }

    fun refresh() {
        try {
            sync()
        } catch (e: Exception) {
            backend.report(e)
        }
    }

    override fun onStateChanged(source: LifecycleOwner, event: Lifecycle.Event) {
        if (event == Lifecycle.Event.ON_START) {
            dismissedLocally = null
            scope.launch { backend.check(false) }
        }
    }

    private fun wanted(d: Decision): ScreenKind? = if (d == dismissedLocally) null else when {
        d.status == DecisionStatus.FORCE_UPDATE && d.update != null -> ScreenKind.FORCE_UPDATE
        d.status == DecisionStatus.MAINTENANCE && d.maintenance != null -> ScreenKind.MAINTENANCE
        d.status == DecisionStatus.SOFT_UPDATE && d.shouldPrompt && d.update != null -> ScreenKind.SOFT_UPDATE
        else -> null
    }

    private fun sync() {
        if (dismissedLocally != null && dismissedLocally != decision) dismissedLocally = null
        val kind = wanted(decision)
        val target = resumed?.takeIf { it === settled && !VersionFloorPresenter.isHostInternal(it) }
        val current = shown
        if (current != null && (kind != current.kind || target !== current.activity || !sameContent(current.decision, decision))) {
            dismissShown()
        }
        if (kind != null && target != null && shown == null && !target.isFinishing && !target.isDestroyed) {
            show(kind, target)
        }
        syncPolling()
    }

    private fun sameContent(a: Decision, b: Decision) = a.update == b.update && a.maintenance == b.maintenance

    private fun show(kind: ScreenKind, activity: Activity) {
        val shownFor = decision
        val actions = if (kind != ScreenKind.SOFT_UPDATE) backend.actions else object : VersionFloorActions by backend.actions {
            override fun dismissSoftUpdate() {
                dismissedLocally = shownFor
                backend.actions.dismissSoftUpdate()
            }
        }
        val dialog = buildDialog(activity, kind, shownFor, ui, actions, backend::report)
        val entry = Shown(kind, activity, dialog, decision)
        shown = entry
        dialog.setOnDismissListener {
            if (shown === entry) {
                shown = null
                syncPolling()
            }
        }
        try {
            dialog.show()
        } catch (e: RuntimeException) {
            shown = null
            backend.report(e)
        }
    }

    private fun dismissShown() {
        val entry = shown ?: return
        shown = null
        entry.dialog.setOnDismissListener(null)
        try {
            entry.dialog.dismiss()
        } catch (e: RuntimeException) {
            backend.report(e)
        }
    }

    /** While the maintenance screen is visible, re-check every `ttl_seconds`. */
    private fun syncPolling() {
        if (shown?.kind != ScreenKind.MAINTENANCE) {
            pollJob?.cancel()
            pollJob = null
            return
        }
        if (pollJob?.isActive == true) return
        pollJob = scope.launch {
            while (isActive) {
                val ttl = backend.cacheTtlSeconds() ?: break
                if (ttl <= 0) break
                delay(ttl * 1000)
                backend.check(true)
            }
        }
    }

    override fun onActivityResumed(activity: Activity) {
        resumed = activity
        settled = null
        // A Compose host registers when its first frame attaches; wait for that before showing.
        activity.window?.decorView?.post {
            if (resumed === activity) {
                settled = activity
                refresh()
            }
        } ?: run {
            settled = activity
            refresh()
        }
    }

    override fun onActivityPaused(activity: Activity) = leave(activity)

    override fun onActivityDestroyed(activity: Activity) = leave(activity)

    private fun leave(activity: Activity) {
        if (resumed === activity) {
            resumed = null
            settled = null
        }
        if (shown?.activity === activity) dismissShown()
        syncPolling()
    }

    override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) = Unit

    override fun onActivityStarted(activity: Activity) = Unit

    override fun onActivityStopped(activity: Activity) = Unit

    override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) = Unit
}
