package dev.versionfloor

/** Default decision host, one constant (placeholder until the domain decision, TASK-073). */
internal const val DEFAULT_BASE_URL: String = "https://check.versionfloor.invalid"

/** How much the SDK logs. */
public enum class LogLevel { NONE, ERROR, WARNING, INFO, DEBUG }

/** Receives every error the SDK swallows. Called on the thread that hit the error. */
public fun interface ErrorHandler {
    public fun onError(error: Throwable)
}

/** Raised into [ErrorHandler] for failures that are not exceptions, such as an HTTP 500. */
public class VersionFloorException(message: String, cause: Throwable? = null) :
    Exception(message, cause)

/** The ten options of 06 section 3. Build with [Builder]. */
public class VersionFloorOptions private constructor(builder: Builder) {
    public val baseUrl: String = builder.baseUrl
    public val appVersion: String? = builder.appVersion
    public val buildNumber: String? = builder.buildNumber
    public val locale: String? = builder.locale
    public val requestTimeoutMillis: Long = builder.requestTimeoutMillis
    public val autoCheck: Boolean = builder.autoCheck
    public val enabled: Boolean = builder.enabled

    /** Stored here; honored by the Compose gate. */
    public val holdUntilFirstDecision: Boolean = builder.holdUntilFirstDecision
    public val logLevel: LogLevel = builder.logLevel
    public val onError: ErrorHandler? = builder.onError

    public class Builder {
        internal var baseUrl: String = DEFAULT_BASE_URL
        internal var appVersion: String? = null
        internal var buildNumber: String? = null
        internal var locale: String? = null
        internal var requestTimeoutMillis: Long = 5_000
        internal var autoCheck: Boolean = true
        internal var enabled: Boolean = true
        internal var holdUntilFirstDecision: Boolean = false
        internal var logLevel: LogLevel = LogLevel.WARNING
        internal var onError: ErrorHandler? = null

        public fun baseUrl(value: String): Builder = apply { baseUrl = value }

        public fun appVersion(value: String?): Builder = apply { appVersion = value }

        public fun buildNumber(value: String?): Builder = apply { buildNumber = value }

        public fun locale(value: String?): Builder = apply { locale = value }

        public fun requestTimeoutMillis(value: Long): Builder = apply { requestTimeoutMillis = value }

        public fun autoCheck(value: Boolean): Builder = apply { autoCheck = value }

        public fun enabled(value: Boolean): Builder = apply { enabled = value }

        public fun holdUntilFirstDecision(value: Boolean): Builder =
            apply { holdUntilFirstDecision = value }

        public fun logLevel(value: LogLevel): Builder = apply { logLevel = value }

        public fun onError(value: ErrorHandler?): Builder = apply { onError = value }

        public fun build(): VersionFloorOptions = VersionFloorOptions(this)
    }
}
