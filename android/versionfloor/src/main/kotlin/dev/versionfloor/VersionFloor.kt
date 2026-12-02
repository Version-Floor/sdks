package dev.versionfloor

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.ProcessLifecycleOwner
import java.util.concurrent.CopyOnWriteArrayList
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import dev.versionfloor.ui.AndroidUrlOpener
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/** Receives the result of a check on the main thread. */
public fun interface DecisionCallback {
    /** Called with the decision a check resolved to. */
    public fun onDecision(decision: Decision)
}

/** Receives every change of the current decision on the main thread. */
public fun interface DecisionListener {
    /** Called with the new decision. */
    public fun onDecisionChanged(decision: Decision)
}

/** Removes the listener it was returned for. */
public class ListenerHandle internal constructor(private val onRemove: () -> Unit) {
    /** Stops delivery to the listener; safe to call more than once. */
    public fun remove(): Unit = onRemove()
}

/** Replaceable parts of the SDK for tests. Anything left null uses the platform implementation. */
internal class Dependencies(
    val clock: Clock? = null,
    val transport: Transport? = null,
    val storage: Storage? = null,
    val environment: Environment? = null,
    val urlOpener: UrlOpener? = null,
    val io: CoroutineDispatcher? = null,
    val poster: MainPoster? = null,
    val lifecycle: Lifecycle? = null,
)

/** Entry point of the SDK. Public methods never throw. */
public object VersionFloor {
    private class Instance(
        val machine: StateMachine,
        val scope: CoroutineScope,
        val reporter: Reporter,
        val poster: MainPoster,
        val opener: UrlOpener,
        val holdUntilFirstDecision: Boolean,
    ) {
        @Volatile var stopForeground: (() -> Unit)? = null
    }

    private val lock = Any()
    private val flow = MutableStateFlow(Decision.FALLBACK)
    private val resolved = MutableStateFlow(false)
    private val listeners = CopyOnWriteArrayList<DecisionListener>()
    @Volatile private var instance: Instance? = null

    /** Current decision: `ok` with source `fallback` until the first check resolves. */
    @JvmStatic
    public val decision: StateFlow<Decision>
        get() = flow

    /**
     * Call once at app start. A second call is ignored and logged. Keeps only the application
     * context and does no disk or network IO on the calling thread.
     */
    @JvmStatic
    @JvmOverloads
    public fun configure(
        context: Context,
        appKey: String,
        options: VersionFloorOptions = VersionFloorOptions.Builder().build(),
    ) {
        configure(context, appKey, options, Dependencies())
    }

    internal fun configure(context: Context, appKey: String, options: VersionFloorOptions, deps: Dependencies) {
        val poster = deps.poster ?: mainPoster()
        val reporter = Reporter(options.logLevel, options.onError, poster)
        val created: Instance
        synchronized(lock) {
            instance?.let {
                it.reporter.log(LogLevel.WARNING, "configure() was already called; ignoring this call")
                return
            }
            try {
                val app = context.applicationContext ?: throw VersionFloorException("No application context")
                val clock = deps.clock ?: SystemClock
                val env = deps.environment ?: AndroidEnvironment(app)
                val scope = CoroutineScope(SupervisorJob() + (deps.io ?: Dispatchers.IO))
                val store = CacheStore(deps.storage ?: SharedPreferencesStorage(app), appKey, clock, reporter)
                val client = DecisionClient(
                    transport = deps.transport ?: HttpUrlConnectionTransport(),
                    clock = clock,
                    baseUrl = options.baseUrl,
                    timeoutMillis = options.requestTimeoutMillis,
                )
                val machine = StateMachine(
                    clock = clock,
                    store = store,
                    client = client,
                    reporter = reporter,
                    scope = scope,
                    enabled = options.enabled,
                    contextProvider = { detect(env, appKey, options) },
                    decision = flow,
                    onDecision = { notifyListeners(poster, reporter, it) },
                    firstResolved = resolved,
                )
                flow.value = Decision.FALLBACK
                resolved.value = false
                created = Instance(
                    machine, scope, reporter, poster, deps.urlOpener ?: AndroidUrlOpener(app),
                    options.holdUntilFirstDecision,
                )
                instance = created
            } catch (e: Throwable) {
                reporter.report(e)
                return
            }
        }
        poster.post { watchForeground(created, deps.lifecycle) }
        if (options.autoCheck) created.scope.launch { created.machine.check() }
    }

    /** Checks on every process transition to foreground (06 section 4), with or without a UI module. */
    private fun watchForeground(created: Instance, override: Lifecycle?) {
        try {
            if (instance !== created) return
            val lifecycle = override ?: ProcessLifecycleOwner.get().lifecycle
            var armed = false
            // A late observer gets the current state replayed; only real transitions count.
            val observer = LifecycleEventObserver { _, event ->
                if (armed && event == Lifecycle.Event.ON_START) created.scope.launch { check(false) }
            }
            lifecycle.addObserver(observer)
            armed = true
            created.stopForeground = { lifecycle.removeObserver(observer) }
        } catch (e: Throwable) {
            created.reporter.report(e)
        }
    }

    /** Resolves the decision. Concurrent calls share one request. Never throws. */
    @JvmStatic
    public suspend fun check(force: Boolean = false): Decision {
        val current = instance
        if (current == null) {
            Reporter(LogLevel.WARNING, null, directPoster).log(LogLevel.WARNING, "check() called before configure()")
            return Decision.FALLBACK
        }
        return try {
            current.machine.check(force)
        } catch (e: kotlin.coroutines.cancellation.CancellationException) {
            throw e
        } catch (e: Throwable) {
            current.reporter.report(e)
            Decision.FALLBACK
        }
    }

    /** Java-friendly [check]; the callback runs on the main thread. */
    @JvmStatic
    public fun check(force: Boolean, callback: DecisionCallback) {
        val current = instance
        if (current == null) {
            deliver(mainPoster(), callback, Decision.FALLBACK)
            return
        }
        current.scope.launch { deliver(current.poster, callback, check(force)) }
    }

    /** Java-friendly [check] without force. */
    @JvmStatic
    public fun check(callback: DecisionCallback): Unit = check(false, callback)

    /** Calls [listener] on the main thread whenever the decision changes. */
    @JvmStatic
    public fun addDecisionListener(listener: DecisionListener): ListenerHandle {
        listeners.add(listener)
        return ListenerHandle { listeners.remove(listener) }
    }

    /** Opens the store page of the current update decision. False when there is none or it was refused. */
    @JvmStatic
    public fun openStore(): Boolean = openUrl(flow.value.update?.storeUrl)

    /** Opens the maintenance link of the current decision, if it has one. */
    @JvmStatic
    public fun openMaintenanceLink(): Boolean = openUrl(flow.value.maintenance?.link?.url)

    /** True once the first check after `configure` has finished, whatever its outcome. For the UI modules. */
    @VersionFloorInternalApi
    @JvmStatic
    public val firstResolved: StateFlow<Boolean>
        get() = resolved

    /** The configured `holdUntilFirstDecision`; false before `configure`. For the UI modules. */
    @VersionFloorInternalApi
    @JvmStatic
    public fun holdUntilFirstDecision(): Boolean = instance?.holdUntilFirstDecision ?: false

    /** `ttl_seconds` of the last response, null before the first one. For the UI modules. */
    @VersionFloorInternalApi
    @JvmStatic
    public fun cacheTtlSeconds(): Long? = instance?.machine?.cacheTtlSeconds

    /** Sends an error from the UI modules to `onError` and the log. */
    @VersionFloorInternalApi
    @JvmStatic
    public fun report(error: Throwable) {
        instance?.reporter?.report(error)
    }

    /** Records a dismissal for the current soft update. */
    @JvmStatic
    public fun dismissSoftUpdate() {
        instance?.machine?.dismissSoft()
    }

    /** Deletes the persisted record including dismissals and sets `ok`/`fallback`. The next check fetches. */
    @JvmStatic
    public fun reset() {
        instance?.machine?.reset()
    }

    internal fun resetForTesting() {
        synchronized(lock) {
            instance?.stopForeground?.invoke()
            instance?.scope?.cancel()
            instance = null
            listeners.clear()
            flow.value = Decision.FALLBACK
            resolved.value = false
        }
    }

    internal fun machineForTesting(): StateMachine? = instance?.machine

    internal fun openUrl(url: String?): Boolean {
        val current = instance ?: return false
        if (url == null) return false
        return try {
            if (!isOpenable(url)) {
                current.reporter.report(VersionFloorException("Refused to open a URL with a disallowed scheme"))
                false
            } else {
                current.opener.open(url)
            }
        } catch (e: Exception) {
            current.reporter.report(e)
            false
        }
    }

    private fun deliver(poster: MainPoster, callback: DecisionCallback, decision: Decision) {
        poster.post { callback.onDecision(decision) }
    }

    private fun notifyListeners(poster: MainPoster, reporter: Reporter, decision: Decision) {
        poster.post {
            for (listener in listeners) {
                try {
                    listener.onDecisionChanged(decision)
                } catch (e: Throwable) {
                    reporter.report(e)
                }
            }
        }
    }

    private fun mainPoster(): MainPoster {
        val handler = Handler(Looper.getMainLooper())
        return MainPoster { handler.post(it) }
    }

    private val directPoster = MainPoster { it.run() }

    /** Detects version, build, locale and OS version once; options override version, build and locale. */
    private fun detect(env: Environment, appKey: String, options: VersionFloorOptions): RequestContext {
        var version = options.appVersion
        var build = options.buildNumber
        if (version == null || build == null) {
            val info = env.packageInfo()
            version = version ?: info.version
            build = build ?: info.build
        }
        if (version.isNullOrEmpty()) throw VersionFloorException("App version is empty")
        return RequestContext(
            key = RequestKey(appKey, env.platform, version, build?.ifEmpty { null }),
            locale = options.locale ?: env.locale(),
            osVersion = env.osVersion(),
        )
    }
}
