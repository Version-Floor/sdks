package com.versionfloor

/** What the app should do. The server decides; the SDK never compares versions. */
public enum class DecisionStatus { OK, SOFT_UPDATE, FORCE_UPDATE, MAINTENANCE }

/** Where a decision came from. */
public enum class DecisionSource { NETWORK, CACHE, STALE_CACHE, FALLBACK }

/** Update details of a soft or force update decision. All texts come from the server. */
public class UpdateInfo @JvmOverloads constructor(
    /** Where the store button leads. */
    public val storeUrl: String,
    /** Headline from the server. */
    public val title: String,
    /** Body text from the server. */
    public val message: String,
    /** Latest released version, when the server sends it. */
    public val latestVersion: String? = null,
    /** Label of the main button, null for the default. */
    public val primaryLabel: String? = null,
    /** Label of the dismiss button of a soft update, null for the default. */
    public val secondaryLabel: String? = null,
    /** Seconds before a dismissed soft update shows again, null when the server sets none. */
    public val repromptAfterSeconds: Long? = null,
) {
    private fun fields() =
        listOf(storeUrl, title, message, latestVersion, primaryLabel, secondaryLabel, repromptAfterSeconds)

    /** Equal when every field is equal. */
    override fun equals(other: Any?): Boolean = other is UpdateInfo && other.fields() == fields()

    /** Hash of the fields that equals compares. */
    override fun hashCode(): Int = fields().hashCode()

    /** Short summary for logs. */
    override fun toString(): String = "UpdateInfo(latestVersion=$latestVersion)"
}

/** Optional link of a maintenance decision; its url has an allowed scheme. */
public class MaintenanceLink(
    /** Button text. */
    public val label: String,
    /** Target, an allowed scheme. */
    public val url: String,
) {
    /** Equal when every field is equal. */
    override fun equals(other: Any?): Boolean =
        other is MaintenanceLink && other.label == label && other.url == url

    /** Hash of the fields that equals compares. */
    override fun hashCode(): Int = 31 * label.hashCode() + url.hashCode()

    /** Short summary for logs. */
    override fun toString(): String = "MaintenanceLink(label=$label)"
}

/** Maintenance details. [endsAt] is epoch milliseconds, null when no end is scheduled. */
public class MaintenanceInfo @JvmOverloads constructor(
    /** Headline from the server. */
    public val title: String,
    /** Body text from the server. */
    public val message: String,
    /** Epoch milliseconds when maintenance ends, null when not scheduled. */
    public val endsAt: Long? = null,
    /** Optional status link. */
    public val link: MaintenanceLink? = null,
) {
    private fun fields() = listOf(title, message, endsAt, link)

    /** Equal when every field is equal. */
    override fun equals(other: Any?): Boolean = other is MaintenanceInfo && other.fields() == fields()

    /** Hash of the fields that equals compares. */
    override fun hashCode(): Int = fields().hashCode()

    /** Short summary for logs. */
    override fun toString(): String = "MaintenanceInfo(endsAt=$endsAt)"
}

/**
 * The resolved state. [fetchedAt] is epoch milliseconds of the response behind it, null for
 * [DecisionSource.FALLBACK]. [shouldPrompt] is false for a soft update inside its re-prompt interval.
 */
public class Decision @JvmOverloads constructor(
    /** What the app should do. */
    public val status: DecisionStatus,
    /** Where this decision came from. */
    public val source: DecisionSource,
    /** False for a soft update that was dismissed and is not due again. */
    public val shouldPrompt: Boolean,
    /** Set for soft and force updates. */
    public val update: UpdateInfo? = null,
    /** Set for maintenance. */
    public val maintenance: MaintenanceInfo? = null,
    /** Policy revision of the response. */
    public val revision: Long? = null,
    /** Id of the rule that matched, when the server sends it. */
    public val ruleId: String? = null,
    /** Epoch milliseconds of the response behind this decision. */
    public val fetchedAt: Long? = null,
) {
    private fun fields() =
        listOf(status, source, shouldPrompt, update, maintenance, revision, ruleId, fetchedAt)

    /** Equal when every field is equal. */
    override fun equals(other: Any?): Boolean = other is Decision && other.fields() == fields()

    /** Hash of the fields that equals compares. */
    override fun hashCode(): Int = fields().hashCode()

    /** Short summary for logs. */
    override fun toString(): String = "Decision($status, $source, shouldPrompt=$shouldPrompt)"

    /** Holds [FALLBACK]. */
    public companion object {
        /** Initial value and the result of every failure path: `ok` with source `fallback`. */
        @JvmField
        public val FALLBACK: Decision = Decision(DecisionStatus.OK, DecisionSource.FALLBACK, false)
    }
}
