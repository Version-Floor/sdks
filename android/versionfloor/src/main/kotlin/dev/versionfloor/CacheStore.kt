package dev.versionfloor

import android.content.Context
import android.content.SharedPreferences
import java.io.IOException
import org.json.JSONObject

internal const val PREFS_NAME = "versionfloor"

private fun isJsonNull(v: Any?) = v == null || v == JSONObject.NULL

internal fun storageKeyFor(appKey: String) = "versionfloor.v1.$appKey"

/** The persisted record: request key, last response, fetch time and dismissals. */
internal class CacheRecord(
    val key: RequestKey,
    /** Null after a failed check cleared the response but kept the dismissals. */
    val response: ParsedResponse?,
    val fetchedAt: Long,
    val dismissals: MutableMap<String, Long> = HashMap(),
) {
    fun encode(): String {
        val keyJson = JSONObject()
            .put("app_key", key.appKey)
            .put("platform", key.platform)
            .put("version", key.version)
        key.build?.let { keyJson.put("build", it) }
        val dismissalsJson = JSONObject()
        dismissals.forEach { (promptKey, at) -> dismissalsJson.put(promptKey, at) }
        return JSONObject()
            .put("v", 1)
            .put("key", keyJson)
            .put("fetched_at", fetchedAt)
            .put("response", response?.toJson() ?: JSONObject.NULL)
            .put("dismissals", dismissalsJson)
            .toString()
    }

    companion object {
        /** A corrupt or unreadable value counts as no record. */
        fun tryDecode(blob: String?): CacheRecord? {
            if (blob == null) return null
            return try {
                val doc = JSONObject(blob)
                if ((doc.opt("v") as? Number)?.toInt() != 1) return null
                val keyJson = doc.opt("key") as? JSONObject ?: return null
                val key = RequestKey(
                    appKey = keyJson.opt("app_key") as? String ?: return null,
                    platform = keyJson.opt("platform") as? String ?: return null,
                    version = keyJson.opt("version") as? String ?: return null,
                    build = keyJson.opt("build").let { b ->
                        if (isJsonNull(b)) null else b as? String ?: return null
                    },
                )
                val fetchedAt = (doc.opt("fetched_at") as? Number)?.toLong() ?: return null
                val rawResponse = doc.opt("response")
                val response = when {
                    isJsonNull(rawResponse) -> null
                    rawResponse is JSONObject -> ParsedResponse.fromJson(rawResponse) ?: return null
                    else -> return null
                }
                val rawDismissals = doc.opt("dismissals") as? JSONObject ?: return null
                val dismissals = HashMap<String, Long>()
                for (name in rawDismissals.keys()) {
                    val at = rawDismissals.opt(name) as? Number ?: return null
                    dismissals[name] = at.toLong()
                }
                CacheRecord(key, response, fetchedAt, dismissals)
            } catch (_: Exception) {
                null
            }
        }
    }
}

/** Reads and writes the one record of an app key. Blocking; run off the main thread. */
internal class CacheStore(
    private val storage: Storage,
    appKey: String,
    private val clock: Clock,
    private val reporter: Reporter,
) {
    private val storageKey = storageKeyFor(appKey)

    /**
     * Loads the record of [key]. A record of another key is dropped (and cleared when
     * [clearMismatch]). Dismissals dated after now are untrusted and deleted (D-67).
     */
    fun load(key: RequestKey, clearMismatch: Boolean = false): CacheRecord? {
        return try {
            val rec = CacheRecord.tryDecode(storage.read(storageKey)) ?: return null
            if (rec.key != key) {
                if (clearMismatch) storage.remove(storageKey)
                return null
            }
            val now = clock.nowMs()
            if (rec.dismissals.values.removeAll { it > now }) save(rec)
            rec
        } catch (e: Exception) {
            reporter.report(e)
            null
        }
    }

    fun save(rec: CacheRecord) {
        try {
            storage.write(storageKey, rec.encode())
        } catch (e: Exception) {
            reporter.report(e)
        }
    }

    fun remove() {
        try {
            storage.remove(storageKey)
        } catch (e: Exception) {
            reporter.report(e)
        }
    }

    /** Drops the cached response and keeps the dismissals. */
    fun clearResponse(rec: CacheRecord) {
        if (rec.dismissals.isEmpty()) {
            remove()
        } else {
            save(CacheRecord(rec.key, null, 0, rec.dismissals))
        }
    }
}

/** `SharedPreferences` file `versionfloor`; the file is opened on first use, off the main thread. */
internal class SharedPreferencesStorage(private val context: Context) : Storage {
    private val prefs: SharedPreferences by lazy {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }

    override fun read(key: String): String? = prefs.getString(key, null)

    override fun write(key: String, value: String) {
        if (!prefs.edit().putString(key, value).commit()) throw IOException("SharedPreferences write failed")
    }

    override fun remove(key: String) {
        if (!prefs.edit().remove(key).commit()) throw IOException("SharedPreferences write failed")
    }
}
