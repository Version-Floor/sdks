package dev.versionfloor

import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class StateMachineTest {
    private val storageKey = storageKeyFor(TEST_APP_KEY)

    private fun check(rig: Rig, force: Boolean = false) = runBlocking { rig.machine.check(force) }

    @Test
    fun theInitialDecisionIsOkFromFallback() {
        val rig = Rig()
        assertEquals(Decision.FALLBACK, rig.machine.decision.value)
        assertEquals(DecisionStatus.OK, Decision.FALLBACK.status)
        assertEquals(DecisionSource.FALLBACK, Decision.FALLBACK.source)
    }

    @Test
    fun disabledMeansOkAndNoIo() {
        val rig = Rig(enabled = false)
        val d = check(rig)
        assertEquals(Decision.FALLBACK, d)
        assertEquals(0, rig.transport.calls.size)
        assertEquals(0, rig.storage.reads + rig.storage.writes)
    }

    @Test
    fun theDecisionCarriesEveryField() {
        val rig = Rig()
        rig.transport.enqueue(fixture("soft_update.json"))
        val d = check(rig)
        assertEquals(DecisionStatus.SOFT_UPDATE, d.status)
        assertNotNull(d.update)
        assertEquals(rig.clock.now, d.fetchedAt)
        assertNotNull(d.revision)
        assertNotNull(d.ruleId)
    }

    @Test
    fun concurrentChecksShareOneRequest() {
        val pool = Executors.newFixedThreadPool(4)
        try {
            val rig = Rig()
            val gate = CountDownLatch(1)
            rig.transport.onCall = { assertTrue(gate.await(5, TimeUnit.SECONDS)) }
            rig.transport.enqueue(fixture("force_update.json"))
            val scope = CoroutineScope(SupervisorJob() + pool.asCoroutineDispatcher())
            val machine = StateMachine(
                rig.clock, rig.store, DecisionClient(rig.transport, rig.clock, "https://x.test", 5_000),
                testReporter(), scope, true, { RequestContext(testKey(), null, "14") },
            )
            val results = runBlocking {
                val calls = List(5) { async(pool.asCoroutineDispatcher()) { machine.check() } }
                Thread.sleep(200)
                gate.countDown()
                calls.awaitAll()
            }
            assertEquals(1, rig.transport.calls.size)
            assertTrue(results.all { it.status == DecisionStatus.FORCE_UPDATE && it == results[0] })
        } finally {
            pool.shutdownNow()
        }
    }

    @Test
    fun aForcedCheckJoiningACacheAnsweredCheckStillFetches() {
        val rig = Rig()
        rig.transport.enqueue(fixture("soft_update.json"))
        check(rig)
        rig.transport.enqueue(fixture("force_update.json"))
        val entered = CountDownLatch(1)
        val release = CountDownLatch(1)
        val gated = object : Storage {
            override fun read(key: String): String? {
                entered.countDown()
                assertTrue(release.await(5, TimeUnit.SECONDS))
                return rig.storage.read(key)
            }

            override fun write(key: String, value: String) = rig.storage.write(key, value)

            override fun remove(key: String) = rig.storage.remove(key)
        }
        val machine = StateMachine(
            rig.clock, CacheStore(gated, TEST_APP_KEY, rig.clock, rig.reporter),
            DecisionClient(rig.transport, rig.clock, "https://x.test", 5_000),
            rig.reporter, testScope(), true, { RequestContext(rig.key, rig.locale, rig.osVersion) },
        )
        val results = runBlocking {
            val hit = async(Dispatchers.Default) { machine.check() }
            assertTrue(entered.await(5, TimeUnit.SECONDS))
            val forced = async(Dispatchers.Default) { machine.check(true) }
            Thread.sleep(150)
            release.countDown()
            listOf(hit.await(), forced.await())
        }
        assertEquals(DecisionSource.CACHE, results[0].source)
        assertEquals(DecisionSource.NETWORK, results[1].source)
        assertEquals(DecisionStatus.FORCE_UPDATE, results[1].status)
        assertEquals(2, rig.transport.calls.size)
    }

    @Test
    fun resetDeletesTheRecordAndTheNextCheckFetches() {
        val rig = Rig()
        rig.transport.enqueue(fixture("soft_update.json"))
        check(rig)
        runBlocking { rig.machine.dismissSoftNow() }
        assertTrue(rig.storage.values[storageKey]!!.contains("dismissals"))
        assertNotNull(rig.machine.cacheTtlSeconds)
        rig.machine.reset()
        assertNull("reset clears the ttl", rig.machine.cacheTtlSeconds)
        assertEquals(Decision.FALLBACK, rig.machine.decision.value)
        assertNull(rig.storage.values[storageKey])
        assertEquals(1, rig.transport.calls.size)
        rig.transport.enqueue(fixture("soft_update.json"))
        val d = check(rig)
        assertEquals(DecisionSource.NETWORK, d.source)
        assertTrue("the dismissal is gone", d.shouldPrompt)
        assertEquals(2, rig.transport.calls.size)
    }

    @Test
    fun osVersionIsSentTrimmedCutAndOmittedWhenEmpty() {
        val cases = mapOf("14" to "14", " 14 " to "14", "y".repeat(40) to "y".repeat(32), "" to null, "   " to null)
        for ((raw, sent) in cases) {
            val rig = Rig(osVersion = raw)
            rig.transport.enqueue(fixture("ok.json"))
            check(rig)
            assertEquals(raw, sent, rig.transport.calls.single().query["os_version"])
        }
    }

    @Test
    fun aChangedOsVersionAloneKeepsTheCachedRecord() {
        val storage = MemoryStorage()
        val clock = FakeClock()
        val first = Rig(clock = clock, storage = storage, osVersion = "14")
        first.transport.enqueue(fixture("force_update.json"))
        check(first)
        val second = Rig(clock = clock, storage = storage, osVersion = "15")
        val d = check(second)
        assertEquals(DecisionSource.CACHE, d.source)
        assertEquals(0, second.transport.calls.size)
    }

    @Test
    fun aDismissalSurvivesTheClearingOfABlockingRecord() {
        val rig = Rig()
        val promptKey = "rul_01JD3K8Q7M2X9V4B6N5C1H0TZA:2.1.0"
        val force = ParsedResponse.parseBody(fixtureBytes("force_update.json"))!!
        val now = rig.clock.now
        rig.store.save(CacheRecord(rig.key, force, now - 100_000_000_000, mutableMapOf(promptKey to now - 1_000)))
        rig.transport.enqueue(TransportResult.Timeout, TransportResult.Timeout)
        assertEquals(Decision.FALLBACK, check(rig))
        val kept = CacheRecord.tryDecode(rig.storage.values[storageKey])!!
        assertNull(kept.response)
        assertEquals(setOf(promptKey), kept.dismissals.keys)
        rig.transport.enqueue(fixture("soft_update.json"))
        val d = check(rig)
        assertEquals(DecisionStatus.SOFT_UPDATE, d.status)
        assertFalse("still dismissed", d.shouldPrompt)
    }

    @Test
    fun aFailedForcedCheckKeepsAFreshSoftCache() {
        val rig = Rig()
        rig.transport.enqueue(fixture("soft_update.json"))
        check(rig)
        rig.transport.enqueue(TransportResult.Timeout, TransportResult.Timeout)
        assertEquals(Decision.FALLBACK, check(rig, force = true))
        assertEquals(DecisionSource.CACHE, check(rig).source)
    }

    @Test
    fun anInvalidResponseIsReportedAndFailsOpen() {
        val errors = mutableListOf<Throwable>()
        val reporter = Reporter(LogLevel.NONE, { errors += it }, directPoster)
        val rig = Rig(reporter = reporter)
        rig.transport.enqueue(fixture("missing_update_object.json"))
        assertEquals(Decision.FALLBACK, check(rig))
        assertEquals(1, errors.size)
    }

    @Test
    fun theRequestHasNoIdentifiers() {
        val rig = Rig()
        rig.transport.enqueue(fixture("ok.json"))
        check(rig)
        val call = rig.transport.calls.single()
        assertEquals(setOf("platform", "version", "build", "locale", "os_version"), call.query.keys)
        assertEquals(mapOf("X-VersionFloor-SDK" to "android/$SDK_VERSION"), call.request.headers)
    }

    @Test
    fun resetDuringAnInFlightCheckDiscardsItsResultAndTheNextCheckFetches() {
        val pool = Executors.newFixedThreadPool(2)
        try {
            val rig = Rig()
            val entered = CountDownLatch(1)
            val release = CountDownLatch(1)
            var first = true
            rig.transport.onCall = {
                if (first) {
                    first = false
                    entered.countDown()
                    assertTrue(release.await(5, TimeUnit.SECONDS))
                }
            }
            rig.transport.enqueue(fixture("force_update.json"), fixture("soft_update.json"))
            val scope = CoroutineScope(SupervisorJob() + pool.asCoroutineDispatcher())
            val machine = StateMachine(
                rig.clock, rig.store, DecisionClient(rig.transport, rig.clock, "https://x.test", 5_000),
                testReporter(), scope, true, { RequestContext(testKey(), null, "14") },
            )
            val stale = scope.async { machine.check() }
            assertTrue(entered.await(5, TimeUnit.SECONDS))
            machine.reset()
            release.countDown()
            runBlocking { stale.await() }
            assertEquals("a stale resolve cannot emit after reset", Decision.FALLBACK, machine.decision.value)
            assertNull("a stale resolve cannot save after reset", rig.storage.values[storageKey])
            assertNull("a stale resolve cannot set the ttl after reset", machine.cacheTtlSeconds)
            val next = runBlocking { machine.check() }
            assertEquals(2, rig.transport.calls.size)
            assertEquals(DecisionStatus.SOFT_UPDATE, next.status)
        } finally {
            pool.shutdownNow()
        }
    }

    @Test
    fun okAndUnknownStatusesCarryRevisionAndRuleId() {
        for (name in listOf("ok.json", "unknown_status.json")) {
            val rig = Rig()
            rig.transport.enqueue(fixture(name))
            val network = check(rig)
            val cached = check(rig)
            assertEquals(DecisionStatus.OK, network.status)
            assertEquals(DecisionSource.CACHE, cached.source)
            val doc = org.json.JSONObject(String(fixtureBytes(name)))
            for (d in listOf(network, cached)) {
                assertEquals(name, if (doc.isNull("revision")) null else doc.getLong("revision"), d.revision)
                assertEquals(name, doc.opt("rule_id") as? String, d.ruleId)
            }
        }
    }

    private class PoolRig(errors: MutableList<Throwable> = mutableListOf()) {
        val pool = Executors.newSingleThreadExecutor()
        val rig = Rig(reporter = Reporter(LogLevel.NONE, { errors += it }, directPoster))
        val machine = StateMachine(
            rig.clock, rig.store, DecisionClient(rig.transport, rig.clock, "https://x.test", 5_000),
            rig.reporter, CoroutineScope(SupervisorJob() + pool.asCoroutineDispatcher()), true,
            { RequestContext(testKey(), null, "14") },
        )

        /** Blocks the only worker thread until [release] is called. */
        val release = CountDownLatch(1)

        fun block() {
            val started = CountDownLatch(1)
            pool.execute { started.countDown(); release.await(5, TimeUnit.SECONDS) }
            assertTrue(started.await(5, TimeUnit.SECONDS))
        }

        fun drain() = pool.submit {}.get(5, TimeUnit.SECONDS)
    }

    @Test
    fun aFetchFailingAfterResetDoesNotCallOnError() {
        val errors = mutableListOf<Throwable>()
        val pool = Executors.newFixedThreadPool(2)
        try {
            val rig = Rig(reporter = Reporter(LogLevel.NONE, { errors += it }, directPoster))
            val entered = CountDownLatch(1)
            val release = CountDownLatch(1)
            rig.transport.onCall = { entered.countDown(); assertTrue(release.await(5, TimeUnit.SECONDS)) }
            rig.transport.enqueue(TransportResult.Timeout, TransportResult.Timeout)
            val scope = CoroutineScope(SupervisorJob() + pool.asCoroutineDispatcher())
            val machine = StateMachine(
                rig.clock, rig.store, DecisionClient(rig.transport, rig.clock, "https://x.test", 5_000),
                rig.reporter, scope, true, { RequestContext(testKey(), null, "14") },
            )
            val stale = scope.async { machine.check() }
            assertTrue(entered.await(5, TimeUnit.SECONDS))
            machine.reset()
            release.countDown()
            runBlocking { stale.await() }
            assertEquals(emptyList<Throwable>(), errors)
        } finally {
            pool.shutdownNow()
        }
    }

    @Test
    fun aDismissalRequestedBeforeResetIsDroppedWhenItRunsAfter() {
        val p = PoolRig()
        try {
            p.rig.transport.enqueue(fixture("soft_update.json"))
            runBlocking { p.machine.check() }
            val writes = p.rig.storage.writes
            p.block()
            p.machine.dismissSoft()
            p.machine.reset()
            p.release.countDown()
            val end = System.nanoTime() + 5_000_000_000
            while (p.rig.storage.values[storageKey] != null && System.nanoTime() < end) Thread.sleep(10)
            p.drain()
            assertEquals(Decision.FALLBACK, p.machine.decision.value)
            assertEquals("only the reset removal wrote", writes + 1, p.rig.storage.writes)
        } finally {
            p.pool.shutdownNow()
        }
    }

    @Test
    fun aCheckRequestedBeforeResetCannotSaveAfterIt() {
        val p = PoolRig()
        try {
            p.rig.transport.enqueue(fixture("force_update.json"))
            p.block()
            runBlocking {
                val stale = async(start = kotlinx.coroutines.CoroutineStart.UNDISPATCHED) { p.machine.check() }
                p.machine.reset()
                p.release.countDown()
                assertEquals(Decision.FALLBACK, stale.await())
            }
            p.drain()
            assertNull(p.rig.storage.values[storageKey])
            assertEquals(Decision.FALLBACK, p.machine.decision.value)
        } finally {
            p.pool.shutdownNow()
        }
    }
}
