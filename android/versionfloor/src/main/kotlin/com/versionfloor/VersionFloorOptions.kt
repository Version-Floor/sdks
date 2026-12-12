package com.versionfloor

/** Default decision host, one constant (placeholder until the domain decision, TASK-073). */
internal const val DEFAULT_BASE_URL: String = "https://check.versionfloor.invalid"

/** How much the SDK logs. */
public enum class LogLevel { NONE, ERROR, WARNING, INFO, DEBUG }

/** Receives every error the SDK swallows. Called on the main thread. */
public fun interface ErrorHandler {
    /** Called with the swallowed error. */
    public fun onError(error: Throwable)
}

/** Raised into [ErrorHandler] for failures that are not exceptions, such as an HTTP 500. */
public class VersionFloorException(message: String, cause: Throwable? = null) :
    Exception(message, cause)

/** The ten options of 06 section 3. Build with [Builder]. */
public class VersionFloorOptions private constructor(builder: Builder) {
    /** Decision host, no trailing path. An empty value uses the default host. */
    public val baseUrl: String = builder.baseUrl.ifEmpty { DEFAULT_BASE_URL }
    /** App version sent with a check, null to read it from the package. */
    public val appVersion: String? = builder.appVersion
    /** Build number sent with a check, null to read it from the package. */
    public val buildNumber: String? = builder.buildNumber
    /** Locale tag sent with a check, null for the device locale. */
    public val locale: String? = builder.locale
    /** Timeout of one request in milliseconds. */
    public val requestTimeoutMillis: Long = builder.requestTimeoutMillis
    /** Whether the SDK checks at configure. Foreground checks run either way. */
    public val autoCheck: Boolean = builder.autoCheck
    /** False turns the SDK off: no request, decision stays `ok`. */
    public val enabled: Boolean = builder.enabled

    /** Stored here; honored by the Compose gate. */
    public val holdUntilFirstDecision: Boolean = builder.holdUntilFirstDecision
    /** How much the SDK logs. */
    public val logLevel: LogLevel = builder.logLevel
    /** Receives every error the SDK swallows, null for none. */
    public val onError: ErrorHandler? = builder.onError

    /** Collects the options; every setter returns the builder. */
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

        /** Sets [VersionFloorOptions.baseUrl]. */
        public fun baseUrl(value: String): Builder = apply { baseUrl = value }

        /** Sets [VersionFloorOptions.appVersion]. */
        public fun appVersion(value: String?): Builder = apply { appVersion = value }

        /** Sets [VersionFloorOptions.buildNumber]. */
        public fun buildNumber(value: String?): Builder = apply { buildNumber = value }

        /** Sets [VersionFloorOptions.locale]. */
        public fun locale(value: String?): Builder = apply { locale = value }

        /** Sets [VersionFloorOptions.requestTimeoutMillis]. */
        public fun requestTimeoutMillis(value: Long): Builder = apply { requestTimeoutMillis = value }

        /** Sets [VersionFloorOptions.autoCheck]. */
        public fun autoCheck(value: Boolean): Builder = apply { autoCheck = value }

        /** Sets [VersionFloorOptions.enabled]. */
        public fun enabled(value: Boolean): Builder = apply { enabled = value }

        /** Sets [VersionFloorOptions.holdUntilFirstDecision]. */
        public fun holdUntilFirstDecision(value: Boolean): Builder =
            apply { holdUntilFirstDecision = value }

        /** Sets [VersionFloorOptions.logLevel]. */
        public fun logLevel(value: LogLevel): Builder = apply { logLevel = value }

        /** Sets [VersionFloorOptions.onError]. */
        public fun onError(value: ErrorHandler?): Builder = apply { onError = value }

        /** Creates the options. */
        public fun build(): VersionFloorOptions = VersionFloorOptions(this)
    }
}
