package com.versionfloor

import java.net.InetAddress
import java.net.ServerSocket
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The real `HttpURLConnection` transport against a loopback server. */
class DecisionClientHttpTest {
    private var handler: (Hit, Int) -> Reply = { _, _ -> Reply(200, fixtureBytes("force_update.json")) }
    private val server = LoopbackServer { hit, n -> handler(hit, n) }
    private val hits get() = server.hits
    private val key = RequestKey(TEST_APP_KEY, "android", "2.0.1", "57")

    @After
    fun stop() = server.stop()

    private fun client(timeoutMillis: Long = 5_000, port: Int = server.port) = DecisionClient(
        HttpUrlConnectionTransport(),
        SystemClock,
        "http://127.0.0.1:$port",
        timeoutMillis,
    )

    private fun fetch(client: DecisionClient = client()) =
        runBlocking { client.fetch(key, "tr-TR", "14") }

    @Test
    fun sendsOnlyTheDocumentedPathQueryAndOneCustomHeader() {
        val outcome = fetch()
        assertNotNull(outcome.response)
        val hit = hits.single()
        assertEquals("/v1/apps/$TEST_APP_KEY/decision", hit.path)
        val params = hit.query.split("&").associate { it.substringBefore("=") to it.substringAfter("=") }
        assertEquals(
            mapOf("platform" to "android", "version" to "2.0.1", "build" to "57", "locale" to "tr-TR", "os_version" to "14"),
            params,
        )
        assertEquals("android/$SDK_VERSION", hit.headers["x-versionfloor-sdk"])
        val platformDefaults = setOf("host", "user-agent", "accept", "connection", "accept-encoding", "x-versionfloor-sdk",
            "pragma", "cache-control") // the last two are added by useCaches = false
        assertEquals(emptySet<String>(), hit.headers.keys - platformDefaults)
    }

    @Test
    fun valuesAreUrlEncodedAndOptionalOnesOmitted() {
        runBlocking { client().fetch(RequestKey(TEST_APP_KEY, "android", "1.0 beta+1", null), null, "  ") }
        val query = hits.single().query
        assertEquals("platform=android&version=1.0%20beta%2B1", query)
    }

    @Test
    fun osVersionIsCutAtThirtyTwoCharacters() {
        runBlocking { client().fetch(key, null, "x".repeat(40)) }
        assertTrue(hits.single().query.contains("os_version=" + "x".repeat(32) + "&").not())
        assertTrue(hits.single().query.endsWith("os_version=" + "x".repeat(32)))
    }

    @Test
    fun aServerErrorIsRetriedOnceAfter500Ms() {
        handler = { _, n -> if (n == 1) Reply(503) else Reply(200, fixtureBytes("force_update.json")) }
        val outcome = fetch()
        assertNotNull(outcome.response)
        assertEquals(2, hits.size)
        val gap = hits[1].at - hits[0].at
        assertTrue("gap $gap ms", gap in 450..1500)
    }

    @Test
    fun twoServerErrorsStopAfterOneRetry() {
        handler = { _, _ -> Reply(500) }
        assertNull(fetch().response)
        assertEquals(2, hits.size)
    }

    @Test
    fun aNetworkErrorIsRetriedOnceAfter500Ms() {
        val dead = ServerSocket(0, 1, InetAddress.getLoopbackAddress()).use { it.localPort }
        val started = System.nanoTime()
        val outcome = fetch(client(port = dead))
        assertNull(outcome.response)
        assertTrue((System.nanoTime() - started) / 1_000_000 >= 450)
        assertEquals(0, hits.size)
    }

    @Test
    fun aTimeoutIsRetriedOnce() {
        handler = { _, _ -> Thread.sleep(1_500); Reply(200, fixtureBytes("ok.json")) }
        val started = System.nanoTime()
        val outcome = fetch(client(timeoutMillis = 300))
        assertNull(outcome.response)
        assertEquals(2, hits.size)
        assertTrue("took ${(System.nanoTime() - started) / 1_000_000} ms", (System.nanoTime() - started) / 1_000_000 in 1_000..2_500)
    }

    @Test
    fun oneAttemptIsCappedAtTheTimeoutEvenWhenTheBodyStalls() {
        val raw = ServerSocket(0, 5, InetAddress.getLoopbackAddress())
        val worker = Thread {
            raw.accept().use { c ->
                val input = c.getInputStream()
                var tail = 0
                while (tail != 0x0d0a0d0a) tail = (tail shl 8) or input.read()
                val out = c.getOutputStream()
                out.write("HTTP/1.1 200 X\r\nContent-Length: 100\r\n\r\n".toByteArray())
                out.flush()
                // One byte every 100 ms: the read timeout never fires, so only the attempt cap can end it.
                repeat(100) {
                    Thread.sleep(100)
                    out.write('a'.code)
                    out.flush()
                }
            }
        }
        worker.start()
        val started = System.nanoTime()
        val result = HttpUrlConnectionTransport().get(Request("http://127.0.0.1:${raw.localPort}/x", emptyMap(), 400))
        val took = (System.nanoTime() - started) / 1_000_000
        raw.close()
        assertTrue(result is TransportResult.Timeout)
        assertTrue("took $took ms", took in 390..4_000)
    }

    @Test
    fun oneAttemptIsCappedAtTheTimeoutEvenWhenTheHeadersTrickle() {
        val raw = ServerSocket(0, 5, InetAddress.getLoopbackAddress())
        val worker = Thread {
            raw.accept().use { c ->
                val input = c.getInputStream()
                var tail = 0
                while (tail != 0x0d0a0d0a) tail = (tail shl 8) or input.read()
                val out = c.getOutputStream()
                out.write("HTTP/1.1 200 X\r\nX-Slow: ".toByteArray())
                out.flush()
                // Headers never finish and the read timeout never fires: only the attempt cap can end it.
                repeat(100) {
                    Thread.sleep(100)
                    out.write('a'.code)
                    out.flush()
                }
            }
        }
        worker.start()
        val started = System.nanoTime()
        val result = HttpUrlConnectionTransport().get(Request("http://127.0.0.1:${raw.localPort}/x", emptyMap(), 400))
        val took = (System.nanoTime() - started) / 1_000_000
        raw.close()
        assertTrue(result is TransportResult.Timeout)
        assertTrue("took $took ms", took in 390..4_000)
    }

    @Test
    fun clientErrorsAreNotRetried() {
        for (status in listOf(400, 404, 429)) {
            hits.clear()
            handler = { _, _ -> Reply(status, "{\"error\":{}}".toByteArray()) }
            assertNull("status $status", fetch().response)
            assertEquals("status $status", 1, hits.size)
        }
    }

    @Test
    fun anInvalidOrOversizedOkBodyIsNotRetried() {
        handler = { _, _ -> Reply(200, "not json".toByteArray()) }
        assertNull(fetch().response)
        assertEquals(1, hits.size)
        hits.clear()
        handler = { _, _ -> Reply(200, ByteArray(MAX_BODY_BYTES + 100) { 'a'.code.toByte() }) }
        assertNull(fetch().response)
        assertEquals(1, hits.size)
    }

    @Test
    fun aRedirectIsFollowed() {
        handler = { _, n ->
            if (n == 1) Reply(302, headers = mapOf("Location" to "${server.baseUrl}/elsewhere")) else Reply(200, fixtureBytes("force_update.json"))
        }
        assertNotNull(fetch().response)
        assertEquals(listOf("/v1/apps/$TEST_APP_KEY/decision", "/elsewhere"), hits.map { it.path })
    }
}
