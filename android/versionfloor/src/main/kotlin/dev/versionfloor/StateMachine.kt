package dev.versionfloor

import java.util.concurrent.atomic.AtomicInteger
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** What a request is built from. Null from the provider means no IO (unsupported or failed detection). */
internal class RequestContext(val key: RequestKey, val locale: String?, val osVersion: String?)

/** The client state machine of 06 section 4, behind injectable clock, transport and storage. */
internal class StateMachine(
    private val clock: Clock,
    private val store: CacheStore,
    private val client: DecisionClient,
    private val reporter: Reporter,
    private val scope: CoroutineScope,
    private val enabled: Boolean,
    private val contextProvider: () -> RequestContext?,
    val decision: MutableStateFlow<Decision> = MutableStateFlow(Decision.FALLBACK),
    private val onDecision: (Decision) -> Unit = {},
    private val firstResolved: MutableStateFlow<Boolean> = MutableStateFlow(false),
) {
    /** `ttl_seconds` of the last response behind a decision; null before the first one. */
    @Volatile var cacheTtlSeconds: Long? = null
        private set

    @Volatile private var context: RequestContext? = null
    private val storeLock = Mutex()
    private val stateLock = Any()
    private var inFlight: Deferred<Decision>? = null
    private var inFlightForced = false
    private var operations: Job? = null
    private val generation = AtomicInteger()

    /**
     * Concurrent calls share one request. A forced call joining a check answered from cache
     * (no request) runs its own forced check. Never throws, except to propagate the caller's cancellation.
     */
    suspend fun check(force: Boolean = false): Decision {
        var rejoin = false
        var gen = 0
        val running = synchronized(stateLock) {
            gen = generation.get()
            val current = inFlight?.takeIf { !it.isCompleted }
            if (current != null) {
                rejoin = force && !inFlightForced
                current
            } else {
                inFlightForced = force
                scope.async { run(force, gen) }.also { job ->
                    inFlight = job
                    job.invokeOnCompletion { synchronized(stateLock) { if (inFlight === job) inFlight = null } }
                }
            }
        }
        val result = try {
            running.await()
        } catch (e: CancellationException) {
            currentCoroutineContext().ensureActive()
            decision.value
        }
        return if (rejoin && result.source == DecisionSource.CACHE && gen == generation.get()) check(true) else result
    }

    /** Records a dismissal for the current soft update. Ordered before the next check. */
    fun dismissSoft() {
        val gen = generation.get()
        enqueue { dismissSoftNow(gen) }
    }

    /** Deletes the record and its dismissals and sets `ok`/`fallback`; starts no request. */
    fun reset() {
        val gen = synchronized(stateLock) {
            inFlight = null
            generation.incrementAndGet()
        }
        cacheTtlSeconds = null
        emit(Decision.FALLBACK, gen)
        enqueue { storeLock.withLock { store.remove() } }
    }

    /** Replaces the version and build of the request key (scenario event `version_changed`). */
    fun updateVersion(version: String, build: String?) {
        val current = context ?: return
        context = RequestContext(current.key.copy(version = version, build = build), current.locale, current.osVersion)
    }

    suspend fun dismissSoftNow(gen: Int = generation.get()): Decision {
        return try {
            storeLock.withLock {
                if (gen != generation.get()) return decision.value
                val current = decision.value
                val key = context?.key
                if (current.status != DecisionStatus.SOFT_UPDATE || key == null) return current
                val rec = store.load(key)
                val response = rec?.response
                if (rec == null || response == null || response.status != DecisionStatus.SOFT_UPDATE) return current
                val now = clock.nowMs()
                rec.dismissals[response.promptKey] = now
                store.save(rec)
                emit(decide(rec, current.source, now, gen), gen)
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            reporter.report(e)
            decision.value
        }
    }

    private fun enqueue(block: suspend () -> Unit) {
        synchronized(stateLock) {
            val previous = operations
            operations = scope.launch {
                previous?.join()
                try {
                    block()
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    reporter.report(e)
                }
            }
        }
    }

    private fun resolveContext(): RequestContext? {
        if (!enabled) return null
        context?.let { return it }
        return try {
            contextProvider()?.also { context = it }
        } catch (e: Exception) {
            reporter.report(e)
            null
        }
    }

    private suspend fun run(force: Boolean, gen: Int): Decision {
        try {
            return runCheck(force, gen)
        } finally {
            if (gen == generation.get()) firstResolved.value = true
        }
    }

    private suspend fun runCheck(force: Boolean, gen: Int): Decision {
        try {
            val ctx = resolveContext() ?: return emit(Decision.FALLBACK, gen)
            synchronized(stateLock) { operations }?.join()
            if (gen != generation.get()) return decision.value
            val key = ctx.key
            val rec = storeLock.withLock { store.load(key, clearMismatch = true) }
            val first = clock.nowMs()
            val cached = rec?.response
            if (rec != null && cached != null && !force && first >= rec.fetchedAt &&
                first - rec.fetchedAt < cached.ttlSeconds * 1000
            ) {
                return emit(decide(rec, DecisionSource.CACHE, first, gen), gen)
            }

            val outcome = client.fetch(key, ctx.locale, ctx.osVersion)
            val now = clock.nowMs()
            val fresh = outcome.response
            if (fresh != null) {
                return storeLock.withLock {
                    if (gen != generation.get()) return decision.value
                    val latest = store.load(key)
                    val next = CacheRecord(key, fresh, now, latest?.dismissals ?: HashMap())
                    store.save(next)
                    emit(decide(next, DecisionSource.NETWORK, now, gen), gen)
                }
            }

            if (gen != generation.get()) return decision.value
            reporter.report(outcome.error ?: VersionFloorException("Check failed"))
            return storeLock.withLock {
                if (gen != generation.get()) return decision.value
                val latest = store.load(key)
                val old = latest?.response
                val blocking = old != null &&
                    (old.status == DecisionStatus.FORCE_UPDATE || old.status == DecisionStatus.MAINTENANCE)
                if (latest != null && old != null && blocking && now >= latest.fetchedAt &&
                    now - latest.fetchedAt < (old.ttlSeconds + old.staleIfErrorSeconds) * 1000
                ) {
                    return emit(decide(latest, DecisionSource.STALE_CACHE, now, gen), gen)
                }
                if (latest != null && blocking) store.clearResponse(latest)
                emit(Decision.FALLBACK, gen)
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            reporter.report(e)
            return if (gen == generation.get()) emit(Decision.FALLBACK, gen) else decision.value
        }
    }

    private fun emit(value: Decision, gen: Int): Decision {
        synchronized(stateLock) {
            if (gen != generation.get()) return decision.value
            if (decision.value == value) return value
            decision.value = value
        }
        try {
            onDecision(value)
        } catch (e: Exception) {
            reporter.report(e)
        }
        return value
    }

    private fun decide(rec: CacheRecord, source: DecisionSource, now: Long, gen: Int): Decision {
        val r = rec.response!!
        synchronized(stateLock) { if (gen == generation.get()) cacheTtlSeconds = r.ttlSeconds }
        var shouldPrompt = r.status != DecisionStatus.OK
        if (r.status == DecisionStatus.SOFT_UPDATE) {
            val at = rec.dismissals[r.promptKey]
            val repromptMs = (r.update?.repromptAfterSeconds ?: 0L) * 1000
            shouldPrompt = at == null || now - at >= repromptMs
        }
        return Decision(r.status, source, shouldPrompt, r.update, r.maintenance, r.revision, r.ruleId, rec.fetchedAt)
    }
}
