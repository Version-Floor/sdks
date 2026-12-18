package com.versionfloor

import java.io.ByteArrayOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.util.concurrent.ExecutionException
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException
import java.util.concurrent.atomic.AtomicReference
import java.net.URLEncoder

private const val RETRY_DELAY_MS = 500L
private const val MAX_OS_VERSION_LENGTH = 32

/** The persisted identity of a request. `os_version` and `locale` are not part of it. */
internal data class RequestKey(
    val appKey: String,
    val platform: String,
    val version: String,
    val build: String?,
)

/** Outcome of one fetch: a valid response, or the error that ended it. */
internal class FetchOutcome(val response: ParsedResponse?, val error: Throwable?)

/** Trims, cuts to 32 characters and omits an empty value. */
internal fun normalizeOsVersion(raw: String?): String? {
    var value = (raw ?: "").trim()
    if (value.length > MAX_OS_VERSION_LENGTH) {
        value = value.substring(0, MAX_OS_VERSION_LENGTH)
        if (Character.isHighSurrogate(value.last())) value = value.dropLast(1)
    }
    return value.ifEmpty { null }
}

/** One GET with one retry; no caching and no policy. */
internal class DecisionClient(
    private val transport: Transport,
    private val clock: Clock,
    private val baseUrl: String,
    private val timeoutMillis: Long,
) {
    fun buildUrl(key: RequestKey, locale: String?, osVersion: String?): String {
        val query = ArrayList<Pair<String, String>>()
        query += "platform" to key.platform
        query += "version" to key.version
        if (!key.build.isNullOrEmpty()) query += "build" to key.build
        if (!locale.isNullOrEmpty()) query += "locale" to locale
        normalizeOsVersion(osVersion)?.let { query += "os_version" to it }
        val qs = query.joinToString("&") { (k, v) -> "${encode(k)}=${encode(v)}" }
        return "${baseUrl.trimEnd('/')}/v1/apps/${encode(key.appKey)}/decision?$qs"
    }

    suspend fun fetch(key: RequestKey, locale: String?, osVersion: String?): FetchOutcome {
        val request = try {
            Request(
                url = buildUrl(key, locale, osVersion),
                headers = mapOf("X-VersionFloor-SDK" to "android/$SDK_VERSION"),
                timeoutMillis = timeoutMillis,
            )
        } catch (e: Exception) {
            return FetchOutcome(null, VersionFloorException("Invalid request", e))
        }
        var error: Throwable = VersionFloorException("No attempt was made")
        for (attempt in 0..1) {
            if (attempt == 1) clock.delay(RETRY_DELAY_MS)
            val result = try {
                transport.get(request)
            } catch (e: Exception) {
                TransportResult.NetworkError(e)
            }
            when (result) {
                is TransportResult.Response -> {
                    if (result.status == 200) {
                        val parsed = ParsedResponse.parseBody(result.body)
                            ?: return FetchOutcome(null, VersionFloorException("Invalid decision response"))
                        return FetchOutcome(parsed, null)
                    }
                    error = VersionFloorException("HTTP ${result.status}")
                    if (result.status < 500) return FetchOutcome(null, error)
                }
                is TransportResult.Timeout -> error = VersionFloorException("Request timed out")
                is TransportResult.NetworkError -> error = VersionFloorException("Network error", result.cause)
            }
        }
        return FetchOutcome(null, error)
    }

    // URLEncoder writes a space as '+'; %20 is unambiguous in a path or query.
    private fun encode(value: String) = URLEncoder.encode(value, "UTF-8").replace("+", "%20")
}

/** `HttpURLConnection` transport: no HTTP cache, redirects followed by the platform rules, one custom header. */
internal class HttpUrlConnectionTransport : Transport {
    override fun get(request: Request): TransportResult {
        val timeout = request.timeoutMillis.coerceIn(1, Int.MAX_VALUE.toLong()).toInt()
        val connection = AtomicReference<HttpURLConnection?>()
        // One cap per attempt, DNS included: the caller stops waiting at the deadline.
        val task = WORKERS.submit<TransportResult> { attempt(request, timeout, connection) }
        return try {
            task.get(timeout.toLong(), TimeUnit.MILLISECONDS)
        } catch (_: TimeoutException) {
            task.cancel(true)
            // disconnect() can wait for the blocked reader, so it must not hold the caller.
            WORKERS.execute { connection.get()?.disconnect() }
            TransportResult.Timeout
        } catch (e: ExecutionException) {
            TransportResult.NetworkError(e.cause ?: e)
        } catch (e: InterruptedException) {
            task.cancel(true)
            Thread.currentThread().interrupt()
            TransportResult.NetworkError(e)
        }
    }

    private fun attempt(request: Request, timeout: Int, holder: AtomicReference<HttpURLConnection?>): TransportResult {
        val deadline = System.nanoTime() + timeout * 1_000_000L
        var connection: HttpURLConnection? = null
        return try {
            connection = URL(request.url).openConnection() as HttpURLConnection
            holder.set(connection)
            connection.requestMethod = "GET"
            connection.useCaches = false
            connection.instanceFollowRedirects = true
            connection.connectTimeout = timeout
            connection.readTimeout = timeout
            request.headers.forEach { (name, value) -> connection.setRequestProperty(name, value) }
            val status = connection.responseCode
            val stream = if (status >= 400) connection.errorStream else connection.inputStream
            val body = if (status == 200 && stream != null) readCapped(stream, deadline) else ByteArray(0)
            stream?.close()
            TransportResult.Response(status, body)
        } catch (_: SocketTimeoutException) {
            TransportResult.Timeout
        } catch (_: DeadlineExceeded) {
            TransportResult.Timeout
        } catch (e: IOException) {
            TransportResult.NetworkError(e)
        } finally {
            connection?.disconnect()
        }
    }

    /** Reads at most MAX_BODY_BYTES + 1 bytes so an oversized body is detected but never buffered. */
    private fun readCapped(stream: java.io.InputStream, deadline: Long): ByteArray {
        val out = ByteArrayOutputStream()
        val buffer = ByteArray(4096)
        while (out.size() <= MAX_BODY_BYTES) {
            if (System.nanoTime() > deadline) throw DeadlineExceeded()
            val read = stream.read(buffer, 0, minOf(buffer.size, MAX_BODY_BYTES + 1 - out.size()))
            if (read < 0) break
            out.write(buffer, 0, read)
        }
        return out.toByteArray()
    }

    private class DeadlineExceeded : IOException()

    private companion object {
        val WORKERS: ExecutorService = Executors.newCachedThreadPool { r ->
            Thread(r, "versionfloor-http").apply { isDaemon = true }
        }
    }
}
