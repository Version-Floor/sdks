package dev.versionfloor

import android.app.Application
import android.content.pm.PackageInfo
import android.os.Build
import android.os.Looper
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import androidx.test.core.app.ApplicationProvider
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowLog
import org.robolectric.util.ReflectionHelpers

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AndroidTest {
    private val app: Application = ApplicationProvider.getApplicationContext()
    private val storageKey = storageKeyFor(TEST_APP_KEY)
    private val pool = Executors.newSingleThreadExecutor()

    @After
    fun tearDown() {
        VersionFloor.resetForTesting()
        pool.shutdownNow()
    }

    private fun prefs() = app.getSharedPreferences("versionfloor", 0)

    private fun rigOnPrefs(clock: FakeClock = FakeClock(), transport: ScriptedTransport = ScriptedTransport(), key: RequestKey = testKey()) =
        Rig(clock = clock, storage = MemoryStorage(), transport = transport, key = key).let {
            // Same rig, but the store reads and writes the real SharedPreferences file.
            val storage = SharedPreferencesStorage(app)
            val store = CacheStore(storage, TEST_APP_KEY, clock, testReporter())
            Triple(store, clock, transport) to StateMachine(
                clock, store, DecisionClient(transport, clock, "https://x.test", 5_000), testReporter(),
                testScope(), true, { RequestContext(key, null, "14") },
            )
        }

    @Test
    fun theRecordIsOneJsonStringPerAppKeyInTheVersionfloorFile() {
        val (parts, machine) = rigOnPrefs(transport = ScriptedTransport(fixture("force_update.json")))
        runBlocking { machine.check() }
        val stored = prefs().getString(storageKey, null)!!
        val rec = CacheRecord.tryDecode(stored)!!
        assertEquals(testKey(), rec.key)
        assertEquals(parts.second.now, rec.fetchedAt)
        assertEquals(DecisionStatus.FORCE_UPDATE, rec.response!!.status)
        assertEquals(setOf(storageKey), prefs().all.keys)
    }

    @Test
    fun aCorruptValueCountsAsNoRecord() {
        prefs().edit().putString(storageKey, "{not json").commit()
        val (_, machine) = rigOnPrefs(transport = ScriptedTransport(fixture("ok.json")))
        assertEquals(DecisionSource.NETWORK, runBlocking { machine.check() }.source)
        prefs().edit().putString(storageKey, """{"v":1,"key":{"app_key":"a"},"fetched_at":1}""").commit()
        assertNull(CacheRecord.tryDecode(prefs().getString(storageKey, null)))
    }

    @Test
    fun aRecordWithAHostileUrlCountsAsNoRecord() {
        val good = rigOnPrefs(transport = ScriptedTransport(fixture("force_update.json"))).second
        runBlocking { good.check() }
        val hostile = prefs().getString(storageKey, null)!!.replace(Regex("\"store_url\":\"[^\"]*\""), "\"store_url\":\"javascript:alert(1)\"")
        assertTrue(hostile.contains("javascript:"))
        assertNull(CacheRecord.tryDecode(hostile))
    }

    @Test
    fun aChangedRequestKeyDiscardsAndClearsTheRecord() {
        val clock = FakeClock()
        val (_, first) = rigOnPrefs(clock, ScriptedTransport(fixture("force_update.json")))
        runBlocking { first.check() }
        val transport = ScriptedTransport(TransportResult.Timeout, TransportResult.Timeout)
        val (_, second) = rigOnPrefs(clock, transport, testKey(version = "2.0.2"))
        assertEquals(Decision.FALLBACK, runBlocking { second.check() })
        assertNull(prefs().getString(storageKey, null))
    }

    @Test
    fun aClockRollbackMakesTheRecordNeitherFreshNorStale() {
        val clock = FakeClock()
        val (_, first) = rigOnPrefs(clock, ScriptedTransport(fixture("force_update.json")))
        runBlocking { first.check() }
        clock.now -= 60_000
        val transport = ScriptedTransport(fixture("force_update.json"))
        val (_, refetch) = rigOnPrefs(clock, transport)
        assertEquals(DecisionSource.NETWORK, runBlocking { refetch.check() }.source)
        clock.now -= 60_000
        val failing = ScriptedTransport(TransportResult.Timeout, TransportResult.Timeout)
        val (_, failed) = rigOnPrefs(clock, failing)
        assertEquals(Decision.FALLBACK, runBlocking { failed.check() })
        assertNull(prefs().getString(storageKey, null))
    }

    @Test
    fun aDismissalSurvivesAFailedCheckOnRealPreferences() {
        val clock = FakeClock()
        val (store, machine) = rigOnPrefs(clock, ScriptedTransport(fixture("soft_update.json"))).let { it.first.first to it.second }
        runBlocking { machine.check(); machine.dismissSoftNow() }
        clock.now += 1_000
        val failing = ScriptedTransport(TransportResult.Timeout, TransportResult.Timeout)
        val (_, again) = rigOnPrefs(clock, failing)
        assertEquals(Decision.FALLBACK, runBlocking { again.check(force = true) })
        assertEquals(1, store.load(testKey())!!.dismissals.size)
    }

    @Test
    fun detectionReadsVersionBuildLocaleAndRelease() {
        val info = PackageInfo().apply {
            packageName = app.packageName
            versionName = "3.4.5"
            longVersionCode = 99
        }
        shadowOf(app.packageManager).installPackage(info)
        ReflectionHelpers.setStaticField(Build.VERSION::class.java, "RELEASE", "14")
        val env = AndroidEnvironment(app)
        val details = env.packageInfo()
        assertEquals("3.4.5", details.version)
        assertEquals("99", details.build)
        assertEquals("14", env.osVersion())
        assertEquals("android", env.platform)
        assertNotNull(env.locale())
        assertEquals("en-US", env.locale())
    }

    @Test
    fun theOsVersionReaderIsInjectable() {
        assertEquals("99", AndroidEnvironment(app) { "99" }.osVersion())
    }

    @Test
    fun configureDoesNoIoAndAnAutoCheckRunsOffTheMainThread() {
        val threads = CopyOnWriteArrayList<Thread>()
        val storage = object : Storage {
            override fun read(key: String): String? = null.also { threads += Thread.currentThread() }
            override fun write(key: String, value: String) { threads += Thread.currentThread() }
            override fun remove(key: String) { threads += Thread.currentThread() }
        }
        val transport = ScriptedTransport(fixture("force_update.json"))
        transport.onCall = { threads += Thread.currentThread() }
        val deps = Dependencies(transport = transport, storage = storage, environment = TestEnvironment(), io = pool.asCoroutineDispatcher())
        VersionFloor.configure(app, TEST_APP_KEY, VersionFloorOptions.Builder().autoCheck(false).build(), deps)
        assertTrue(threads.isEmpty())
        VersionFloor.resetForTesting()
        VersionFloor.configure(app, TEST_APP_KEY, VersionFloorOptions.Builder().build(), deps)
        pool.submit {}.get(5, TimeUnit.SECONDS)
        waitFor { VersionFloor.decision.value.status == DecisionStatus.FORCE_UPDATE }
        assertTrue(threads.isNotEmpty())
        assertFalse(threads.any { it === Looper.getMainLooper().thread })
    }

    @Test
    fun aHeadlessAppChecksOnEveryForegroundTransition() {
        lateinit var registry: LifecycleRegistry
        val owner = object : LifecycleOwner {
            override val lifecycle: Lifecycle get() = registry
        }
        registry = LifecycleRegistry.createUnsafe(owner)
        registry.handleLifecycleEvent(Lifecycle.Event.ON_CREATE)
        registry.handleLifecycleEvent(Lifecycle.Event.ON_START)
        val transport = ScriptedTransport(fixture("force_update.json"), fixture("maintenance.json"))
        val deps = Dependencies(
            transport = transport, storage = MemoryStorage(), environment = TestEnvironment(),
            io = pool.asCoroutineDispatcher(), poster = directPoster, lifecycle = registry,
        )
        VersionFloor.configure(app, TEST_APP_KEY, VersionFloorOptions.Builder().autoCheck(false).build(), deps)
        pool.submit {}.get(5, TimeUnit.SECONDS)
        assertEquals(0, transport.calls.size)
        registry.handleLifecycleEvent(Lifecycle.Event.ON_STOP)
        registry.handleLifecycleEvent(Lifecycle.Event.ON_START)
        waitFor { VersionFloor.decision.value.status == DecisionStatus.FORCE_UPDATE }
        assertEquals(1, transport.calls.size)
    }

    @Test
    fun aSecondConfigureIsIgnoredAndLogged() {
        val deps = Dependencies(environment = TestEnvironment(), storage = MemoryStorage(), transport = ScriptedTransport())
        val options = VersionFloorOptions.Builder().autoCheck(false).build()
        VersionFloor.configure(app, TEST_APP_KEY, options, deps)
        val machine = VersionFloor.machineForTesting()
        VersionFloor.configure(app, "vf_pub_other", options, deps)
        assertTrue(machine === VersionFloor.machineForTesting())
        assertTrue(ShadowLog.getLogsForTag("VersionFloor").any { it.msg.contains("already called") })
    }

    @Test
    fun callbacksAndListenersRunOnTheMainLooper() {
        val transport = ScriptedTransport(fixture("force_update.json"), fixture("maintenance.json"))
        val deps = Dependencies(transport = transport, storage = MemoryStorage(), environment = TestEnvironment(), io = pool.asCoroutineDispatcher())
        VersionFloor.configure(app, TEST_APP_KEY, VersionFloorOptions.Builder().autoCheck(false).build(), deps)
        val seen = CopyOnWriteArrayList<Pair<String, Boolean>>()
        val handle = VersionFloor.addDecisionListener { seen += "listener:${it.status}" to (Looper.myLooper() === Looper.getMainLooper()) }
        VersionFloor.check(false) { seen += "callback:${it.status}" to (Looper.myLooper() === Looper.getMainLooper()) }
        waitFor { seen.size >= 2 }
        assertEquals(setOf("listener:FORCE_UPDATE", "callback:FORCE_UPDATE"), seen.map { it.first }.toSet())
        assertTrue(seen.all { it.second })
        handle.remove()
        VersionFloor.check(true) { seen += "callback:${it.status}" to true }
        waitFor { seen.size >= 3 }
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(3, seen.size)
        assertEquals(DecisionStatus.MAINTENANCE, VersionFloor.decision.value.status)
    }

    @Test
    fun onErrorIsDeliveredOnTheMainLooper() {
        val where = CopyOnWriteArrayList<Boolean>()
        val options = VersionFloorOptions.Builder().autoCheck(false)
            .onError { where += Looper.myLooper() === Looper.getMainLooper() }.build()
        val transport = ScriptedTransport(response(500, ""), response(500, ""))
        val deps = Dependencies(transport = transport, storage = MemoryStorage(), environment = TestEnvironment(), io = pool.asCoroutineDispatcher())
        VersionFloor.configure(app, TEST_APP_KEY, options, deps)
        assertEquals(Decision.FALLBACK, runBlocking { VersionFloor.check() })
        waitFor { where.isNotEmpty() }
        assertEquals(listOf(true), where.toList())
    }

    @Test
    fun hostileUrlsAreNeverOpened() {
        val opened = mutableListOf<String>()
        val opener = object : UrlOpener {
            override fun open(url: String): Boolean = opened.add(url)
        }
        val deps = Dependencies(transport = ScriptedTransport(fixture("hostile_url_javascript.json")), storage = MemoryStorage(), environment = TestEnvironment(), urlOpener = opener, io = pool.asCoroutineDispatcher())
        VersionFloor.configure(app, TEST_APP_KEY, VersionFloorOptions.Builder().autoCheck(false).build(), deps)
        assertEquals(Decision.FALLBACK, runBlocking { VersionFloor.check() })
        assertFalse(VersionFloor.openStore())
        assertFalse(VersionFloor.openUrl("javascript:alert(1)"))
        assertFalse(VersionFloor.openUrl("intent://x#Intent;end"))
        assertFalse(VersionFloor.openUrl("file:///etc/passwd"))
        assertTrue(opened.isEmpty())
        assertTrue(VersionFloor.openUrl("market://details?id=a.b"))
        assertEquals(listOf("market://details?id=a.b"), opened)
    }

    @Test
    fun checkBeforeConfigureFailsOpen() {
        assertEquals(Decision.FALLBACK, runBlocking { VersionFloor.check() })
        assertFalse(VersionFloor.openStore())
    }

    private fun waitFor(condition: () -> Boolean) {
        val end = System.nanoTime() + 5_000_000_000
        while (!condition() && System.nanoTime() < end) {
            shadowOf(Looper.getMainLooper()).idle()
            Thread.sleep(10)
        }
        shadowOf(Looper.getMainLooper()).idle()
        assertTrue("condition not reached", condition())
    }
}
