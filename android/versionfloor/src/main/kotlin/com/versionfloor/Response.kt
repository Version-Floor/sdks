package com.versionfloor

import java.net.URI
import java.net.URISyntaxException
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone
import org.json.JSONException
import org.json.JSONObject

internal const val MAX_BODY_BYTES = 65_536
private const val MAX_SECONDS = 3_153_600_000L
private val ALLOWED_SCHEMES = setOf("https", "itms-apps", "market")
private val SCHEME = Regex("^([A-Za-z][A-Za-z0-9+.-]*):")
private val ISO_DATE =
    Regex("^(\\d{4})-(\\d{2})-(\\d{2})T(\\d{2}):(\\d{2}):(\\d{2})(?:\\.(\\d{1,9}))?(Z|[+-]\\d{2}:?\\d{2})$")

/** True when [url] starts with an allowed scheme (06 section 4). */
internal fun hasAllowedScheme(url: Any?): Boolean {
    if (url !is String) return false
    val match = SCHEME.find(url) ?: return false
    return match.groupValues[1].lowercase(Locale.ROOT) in ALLOWED_SCHEMES
}

/** Gate for every URL the SDK opens: allowed scheme and a parseable URI. */
internal fun isOpenable(url: String): Boolean {
    if (!hasAllowedScheme(url)) return false
    return try {
        URI(url).scheme?.lowercase(Locale.ROOT) in ALLOWED_SCHEMES
    } catch (_: URISyntaxException) {
        false
    }
}

/** A validated decision response in the shape the cache stores (the wire shape). */
internal class ParsedResponse(
    val status: DecisionStatus,
    val ttlSeconds: Long,
    val staleIfErrorSeconds: Long,
    val revision: Long? = null,
    val ruleId: String? = null,
    val promptKey: String = "",
    val update: UpdateInfo? = null,
    val maintenance: MaintenanceInfo? = null,
) {
    fun toJson(): JSONObject {
        val json = JSONObject()
        json.put("status", wireStatus(status))
        json.put("revision", revision ?: JSONObject.NULL)
        json.put("rule_id", ruleId ?: JSONObject.NULL)
        json.put("prompt_key", promptKey)
        json.put("update", update?.let(::updateJson) ?: JSONObject.NULL)
        json.put("maintenance", maintenance?.let(::maintenanceJson) ?: JSONObject.NULL)
        json.put(
            "cache",
            JSONObject().put("ttl_seconds", ttlSeconds).put("stale_if_error_seconds", staleIfErrorSeconds),
        )
        return json
    }

    private fun updateJson(u: UpdateInfo) = JSONObject()
        .put("store_url", u.storeUrl)
        .put("title", u.title)
        .put("message", u.message)
        .put("latest_version", u.latestVersion ?: JSONObject.NULL)
        .put("primary_label", u.primaryLabel ?: JSONObject.NULL)
        .put("secondary_label", u.secondaryLabel ?: JSONObject.NULL)
        .put("reprompt_after_seconds", u.repromptAfterSeconds ?: JSONObject.NULL)

    private fun maintenanceJson(m: MaintenanceInfo) = JSONObject()
        .put("title", m.title)
        .put("message", m.message)
        .put("ends_at", m.endsAt?.let(::formatIso) ?: JSONObject.NULL)
        .put(
            "link",
            m.link?.let { JSONObject().put("label", it.label).put("url", it.url) } ?: JSONObject.NULL,
        )

    companion object {
        /** Body rules of the contract kit: 1 to 65,536 bytes of UTF-8 JSON. Null means invalid. */
        fun parseBody(body: ByteArray): ParsedResponse? {
            if (body.isEmpty() || body.size > MAX_BODY_BYTES) return null
            return try {
                fromJson(JSONObject(String(body, Charsets.UTF_8)))
            } catch (_: JSONException) {
                null
            }
        }

        /** Validates a decoded document; null means the response is invalid. */
        fun fromJson(doc: JSONObject): ParsedResponse? {
            val status = doc.opt("status") as? String ?: return null
            val cache = doc.opt("cache") as? JSONObject ?: return null
            val ttl = seconds(cache.opt("ttl_seconds")) ?: return null
            val stale = seconds(cache.opt("stale_if_error_seconds")) ?: return null
            val revision = long(doc.opt("revision"))
            val ruleId = doc.opt("rule_id") as? String
            val promptKey = doc.opt("prompt_key") as? String ?: ""
            return when (status) {
                "soft_update", "force_update" -> {
                    val u = doc.opt("update") as? JSONObject ?: return null
                    val title = u.opt("title") as? String ?: return null
                    val message = u.opt("message") as? String ?: return null
                    val storeUrl = u.opt("store_url")
                    if (!hasAllowedScheme(storeUrl)) return null
                    ParsedResponse(
                        status = if (status == "soft_update") DecisionStatus.SOFT_UPDATE else DecisionStatus.FORCE_UPDATE,
                        ttlSeconds = ttl,
                        staleIfErrorSeconds = stale,
                        revision = revision,
                        ruleId = ruleId,
                        promptKey = promptKey,
                        update = UpdateInfo(
                            storeUrl = storeUrl as String,
                            title = title,
                            message = message,
                            latestVersion = u.opt("latest_version") as? String,
                            primaryLabel = u.opt("primary_label") as? String,
                            secondaryLabel = u.opt("secondary_label") as? String,
                            repromptAfterSeconds = seconds(u.opt("reprompt_after_seconds")),
                        ),
                    )
                }
                "maintenance" -> {
                    val m = doc.opt("maintenance") as? JSONObject ?: return null
                    val title = m.opt("title") as? String ?: return null
                    val message = m.opt("message") as? String ?: return null
                    ParsedResponse(
                        status = DecisionStatus.MAINTENANCE,
                        ttlSeconds = ttl,
                        staleIfErrorSeconds = stale,
                        revision = revision,
                        ruleId = ruleId,
                        promptKey = promptKey,
                        maintenance = MaintenanceInfo(
                            title = title,
                            message = message,
                            endsAt = (m.opt("ends_at") as? String)?.let(::parseIso),
                            link = link(m.opt("link")),
                        ),
                    )
                }
                else -> ParsedResponse(
                    status = DecisionStatus.OK,
                    ttlSeconds = ttl,
                    staleIfErrorSeconds = stale,
                    revision = revision,
                    ruleId = ruleId,
                )
            }
        }

        private fun wireStatus(status: DecisionStatus) = when (status) {
            DecisionStatus.OK -> "ok"
            DecisionStatus.SOFT_UPDATE -> "soft_update"
            DecisionStatus.FORCE_UPDATE -> "force_update"
            DecisionStatus.MAINTENANCE -> "maintenance"
        }

        private fun long(v: Any?): Long? {
            if (v !is Number) return null
            val d = v.toDouble()
            if (d.isNaN() || d.isInfinite() || d != Math.floor(d)) return null
            return v.toLong()
        }

        private fun seconds(v: Any?): Long? {
            val n = long(v) ?: return null
            return if (n < 0) null else n.coerceAtMost(MAX_SECONDS)
        }

        private fun link(v: Any?): MaintenanceLink? {
            val obj = v as? JSONObject ?: return null
            val label = obj.opt("label") as? String ?: return null
            val url = obj.opt("url")
            if (!hasAllowedScheme(url)) return null
            return MaintenanceLink(label, url as String)
        }
    }
}

/** Parses an ISO 8601 instant such as `2026-11-11T10:00:00Z` to epoch milliseconds; null if invalid. */
internal fun parseIso(text: String): Long? {
    val m = ISO_DATE.matchEntire(text) ?: return null
    val g = m.groupValues
    val millis = if (g[7].isEmpty()) 0 else g[7].padEnd(3, '0').substring(0, 3).toInt()
    val offsetMinutes = when (val z = g[8]) {
        "Z" -> 0
        else -> {
            val digits = z.substring(1).replace(":", "")
            val total = digits.substring(0, 2).toInt() * 60 + digits.substring(2, 4).toInt()
            if (z[0] == '-') -total else total
        }
    }
    val cal = Calendar.getInstance(TimeZone.getTimeZone("UTC"), Locale.ROOT)
    cal.isLenient = false
    return try {
        cal.clear()
        cal.set(g[1].toInt(), g[2].toInt() - 1, g[3].toInt(), g[4].toInt(), g[5].toInt(), g[6].toInt())
        cal.set(Calendar.MILLISECOND, millis)
        cal.timeInMillis - offsetMinutes * 60_000L
    } catch (_: IllegalArgumentException) {
        null
    }
}

internal fun formatIso(epochMillis: Long): String {
    val format = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.ROOT)
    format.timeZone = TimeZone.getTimeZone("UTC")
    return format.format(epochMillis)
}
