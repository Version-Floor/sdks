package dev.versionfloor

import java.io.File
import java.net.URI
import java.net.URLDecoder
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

internal val TEST_APP_KEY = "vf_pub_a1B2c3D4e5F6g7H8i9J0k1L2"

internal val contractDir: File =
    File(System.getProperty("versionfloor.contract.dir") ?: error("versionfloor.contract.dir is not set"))

internal val directPoster = MainPoster { it.run() }

/** Virtual clock: moves only when the test says so; delays are recorded, never waited. */
internal class FakeClock(var now: Long = 1_800_000_000_000) : Clock {
    val delays = mutableListOf<Long>()

    override fun nowMs(): Long = now

    override suspend fun delay(millis: Long) {
        delays += millis
    }
}

internal class MemoryStorage : Storage {
    val values = mutableMapOf<String, String>()
    var reads = 0
    var writes = 0

    override fun read(key: String): String? {
        reads++
        return values[key]
    }

    override fun write(key: String, value: String) {
        writes++
        values[key] = value
    }

    override fun remove(key: String) {
        writes++
        values.remove(key)
    }
}

/** A captured transport call. [query] is decoded; [rawQuery] is as sent. */
internal class Captured(val request: Request) {
    private val uri = URI(request.url)
    val path: String = uri.rawPath
    val rawQuery: String = uri.rawQuery ?: ""
    val query: Map<String, String> = rawQuery.split("&").filter { it.isNotEmpty() }.associate {
        val (k, v) = it.split("=", limit = 2)
        URLDecoder.decode(k, "UTF-8") to URLDecoder.decode(v, "UTF-8")
    }
}

/** Serves scripted results in order and records every call; an unscripted call fails the test. */
internal class ScriptedTransport(vararg results: TransportResult) : Transport {
    private val queue = ArrayDeque(results.toList())
    val calls = mutableListOf<Captured>()
    var onCall: (() -> Unit)? = null

    fun enqueue(vararg results: TransportResult) = queue.addAll(results.toList())

    val remaining: Int get() = queue.size

    @Synchronized
    override fun get(request: Request): TransportResult {
        calls += Captured(request)
        onCall?.invoke()
        return queue.removeFirstOrNull() ?: throw AssertionError("Transport call without a scripted outcome")
    }
}

internal fun response(status: Int, body: String) = TransportResult.Response(status, body.toByteArray())

internal fun fixtureBytes(name: String): ByteArray = File(contractDir, "fixtures/responses/$name").readBytes()

internal fun fixture(name: String, status: Int = 200) = TransportResult.Response(status, fixtureBytes(name))

internal class TestEnvironment(
    var version: String? = "2.0.1",
    var build: String? = "57",
    var locale: String? = "tr-TR",
    var os: String? = "14",
) : Environment {
    override val platform = "android"

    override fun locale() = locale

    override fun osVersion() = os

    override fun packageInfo() = PackageDetails(version, build)
}

internal fun testScope() = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)

internal fun testReporter() = Reporter(LogLevel.NONE, null, directPoster)

internal fun testKey(version: String = "2.0.1", build: String? = "57") =
    RequestKey(TEST_APP_KEY, "android", version, build)

/** A state machine wired to fakes; every dependency stays reachable for assertions. */
internal class Rig(
    val clock: FakeClock = FakeClock(),
    val storage: MemoryStorage = MemoryStorage(),
    val transport: ScriptedTransport = ScriptedTransport(),
    var key: RequestKey = testKey(),
    var locale: String? = "tr-TR",
    var osVersion: String? = "14",
    enabled: Boolean = true,
    val reporter: Reporter = testReporter(),
) {
    val store = CacheStore(storage, TEST_APP_KEY, clock, reporter)
    val machine = StateMachine(
        clock = clock,
        store = store,
        client = DecisionClient(transport, clock, "https://check.example.test", 5_000),
        reporter = reporter,
        scope = testScope(),
        enabled = enabled,
        contextProvider = { RequestContext(key, locale, osVersion) },
    )
}
