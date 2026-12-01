package dev.versionfloor

/** What the app should do. The server decides; the SDK never compares versions. */
public enum class DecisionStatus { OK, SOFT_UPDATE, FORCE_UPDATE, MAINTENANCE }

/** Where a decision came from. */
public enum class DecisionSource { NETWORK, CACHE, STALE_CACHE, FALLBACK }

/** Update details of a soft or force update decision. All texts come from the server. */
public class UpdateInfo @JvmOverloads constructor(
    public val storeUrl: String,
    public val title: String,
    public val message: String,
    public val latestVersion: String? = null,
    public val primaryLabel: String? = null,
    public val secondaryLabel: String? = null,
    public val repromptAfterSeconds: Long? = null,
) {
    private fun fields() =
        listOf(storeUrl, title, message, latestVersion, primaryLabel, secondaryLabel, repromptAfterSeconds)

    override fun equals(other: Any?): Boolean = other is UpdateInfo && other.fields() == fields()

    override fun hashCode(): Int = fields().hashCode()

    override fun toString(): String = "UpdateInfo(latestVersion=$latestVersion)"
}

/** Optional link of a maintenance decision; its url has an allowed scheme. */
public class MaintenanceLink(public val label: String, public val url: String) {
    override fun equals(other: Any?): Boolean =
        other is MaintenanceLink && other.label == label && other.url == url

    override fun hashCode(): Int = 31 * label.hashCode() + url.hashCode()

    override fun toString(): String = "MaintenanceLink(label=$label)"
}

/** Maintenance details. [endsAt] is epoch milliseconds, null when no end is scheduled. */
public class MaintenanceInfo @JvmOverloads constructor(
    public val title: String,
    public val message: String,
    public val endsAt: Long? = null,
    public val link: MaintenanceLink? = null,
) {
    private fun fields() = listOf(title, message, endsAt, link)

    override fun equals(other: Any?): Boolean = other is MaintenanceInfo && other.fields() == fields()

    override fun hashCode(): Int = fields().hashCode()

    override fun toString(): String = "MaintenanceInfo(endsAt=$endsAt)"
}

/**
 * The resolved state. [fetchedAt] is epoch milliseconds of the response behind it, null for
 * [DecisionSource.FALLBACK]. [shouldPrompt] is false for a soft update inside its re-prompt interval.
 */
public class Decision @JvmOverloads constructor(
    public val status: DecisionStatus,
    public val source: DecisionSource,
    public val shouldPrompt: Boolean,
    public val update: UpdateInfo? = null,
    public val maintenance: MaintenanceInfo? = null,
    public val revision: Long? = null,
    public val ruleId: String? = null,
    public val fetchedAt: Long? = null,
) {
    private fun fields() =
        listOf(status, source, shouldPrompt, update, maintenance, revision, ruleId, fetchedAt)

    override fun equals(other: Any?): Boolean = other is Decision && other.fields() == fields()

    override fun hashCode(): Int = fields().hashCode()

    override fun toString(): String = "Decision($status, $source, shouldPrompt=$shouldPrompt)"

    public companion object {
        /** Initial value and the result of every failure path: `ok` with source `fallback`. */
        @JvmField
        public val FALLBACK: Decision = Decision(DecisionStatus.OK, DecisionSource.FALLBACK, false)
    }
}
