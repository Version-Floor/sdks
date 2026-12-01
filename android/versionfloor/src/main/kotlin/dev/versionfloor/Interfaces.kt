package dev.versionfloor

/** Time source. The scenario runner drives a virtual one. */
internal interface Clock {
    fun nowMs(): Long

    /** Used only for the 500 ms retry backoff. */
    suspend fun delay(millis: Long)
}

internal class Request(val url: String, val headers: Map<String, String>, val timeoutMillis: Long)

internal sealed interface TransportResult {
    class Response(val status: Int, val body: ByteArray) : TransportResult

    object Timeout : TransportResult

    class NetworkError(val cause: Throwable?) : TransportResult
}

internal interface Transport {
    /** Blocking; callers run it off the main thread. Failures are returned, never thrown. */
    fun get(request: Request): TransportResult
}

/** Key-value text storage. Blocking; callers run it off the main thread. */
internal interface Storage {
    fun read(key: String): String?

    fun write(key: String, value: String)

    fun remove(key: String)
}

/** Opens a store or maintenance URL. The real one arrives with TASK-069. */
internal interface UrlOpener {
    fun open(url: String): Boolean
}

/** What the host app and the device tell the SDK. */
internal interface Environment {
    val platform: String

    fun locale(): String?

    /** Raw OS version, `Build.VERSION.RELEASE` on a device. */
    fun osVersion(): String?

    fun packageInfo(): PackageDetails
}

internal class PackageDetails(val version: String?, val build: String?)

/** Delivers work to the main thread. */
internal fun interface MainPoster {
    fun post(block: Runnable)
}

/** Logs by level and forwards errors to `onError` on the main thread; never throws. */
internal class Reporter(
    private val level: LogLevel,
    private val onError: ErrorHandler?,
    private val poster: MainPoster,
    private val sink: (LogLevel, String) -> Unit = ::androidLog,
) {
    fun log(at: LogLevel, message: String) {
        if (level == LogLevel.NONE || at.ordinal > level.ordinal) return
        try {
            sink(at, "[versionfloor] $message")
        } catch (_: Throwable) {
        }
    }

    fun report(error: Throwable) {
        log(LogLevel.ERROR, error.toString())
        val handler = onError ?: return
        try {
            poster.post {
                try {
                    handler.onError(error)
                } catch (_: Throwable) {
                }
            }
        } catch (_: Throwable) {
        }
    }
}

private fun androidLog(level: LogLevel, message: String) {
    val priority = when (level) {
        LogLevel.ERROR -> android.util.Log.ERROR
        LogLevel.WARNING -> android.util.Log.WARN
        LogLevel.INFO -> android.util.Log.INFO
        else -> android.util.Log.DEBUG
    }
    android.util.Log.println(priority, "VersionFloor", message)
}

internal object SystemClock : Clock {
    override fun nowMs(): Long = System.currentTimeMillis()

    override suspend fun delay(millis: Long) = kotlinx.coroutines.delay(millis)
}

/** Placeholder until the real opener of TASK-069. */
internal object NoUrlOpener : UrlOpener {
    override fun open(url: String): Boolean = false
}
