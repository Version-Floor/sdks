package dev.versionfloor

import java.io.File
import kotlinx.coroutines.runBlocking
import org.json.JSONArray
import org.json.JSONObject

private val STATUS = mapOf(
    "ok" to DecisionStatus.OK,
    "soft_update" to DecisionStatus.SOFT_UPDATE,
    "force_update" to DecisionStatus.FORCE_UPDATE,
    "maintenance" to DecisionStatus.MAINTENANCE,
)
private val SOURCE = mapOf(
    "network" to DecisionSource.NETWORK,
    "cache" to DecisionSource.CACHE,
    "stale_cache" to DecisionSource.STALE_CACHE,
    "fallback" to DecisionSource.FALLBACK,
)

/** Loads every scenario of [dir]; an empty directory is an error. */
fun loadScenarios(dir: File): List<JSONObject> {
    val files = dir.listFiles { f -> f.extension == "json" }?.sortedBy { it.name }.orEmpty()
    check(files.isNotEmpty()) { "No scenario files in $dir" }
    return files.map { JSONObject(it.readText()).also { s -> check(s.getString("id") + ".json" == it.name) } }
}

private fun JSONArray.objects() = (0 until length()).map { getJSONObject(it) }

/** Runs one scenario per sdks/contract/README.md "Runner specification". */
fun runScenario(scenario: JSONObject) {
    val id = scenario.getString("id")
    val keyJson = scenario.getJSONObject("request_key")
    var key = RequestKey(
        keyJson.getString("app_key"),
        keyJson.getString("platform"),
        keyJson.getString("version"),
        keyJson.optString("build").ifEmpty { null },
    )
    val osVersion = scenario.getString("os_version")
    val transport = ScriptedTransport()
    val rig = Rig(transport = transport, key = key, locale = null, osVersion = osVersion)
    val steps = scenario.getJSONArray("steps").objects()
    val fixtures = File(contractDir, "fixtures/responses")

    steps.forEachIndexed { index, step ->
        val where = "$id step ${index + 1}"
        rig.clock.now = step.getLong("at_ms")
        val event = step.getJSONObject("event")
        if (event.getString("type") == "clock_set") return@forEachIndexed

        val served = mutableListOf<JSONObject>()
        for (outcome in step.getJSONArray("network").objects()) {
            transport.enqueue(
                when (val type = outcome.getString("type")) {
                    "response" -> {
                        val bytes = File(fixtures, outcome.getString("fixture")).readBytes()
                        runCatching { JSONObject(String(bytes)) }.onSuccess { served += it }
                        TransportResult.Response(outcome.getInt("status"), bytes)
                    }
                    "http" -> TransportResult.Response(outcome.getInt("status"), ByteArray(0))
                    "timeout" -> TransportResult.Timeout
                    "network_error" -> TransportResult.NetworkError(null)
                    else -> throw IllegalStateException("Unknown outcome type: $type")
                },
            )
        }
        val callsBefore = transport.calls.size

        val decision = runBlocking {
            when (val type = event.getString("type")) {
                "check" -> rig.machine.check(event.optBoolean("force", false))
                "foreground" -> rig.machine.check(false)
                "version_changed" -> {
                    val build = if (event.has("build")) event.getString("build") else null
                    key = key.copy(version = event.getString("version"), build = build)
                    rig.key = key
                    rig.machine.updateVersion(key.version, key.build)
                    rig.machine.check(false)
                }
                "dismiss_soft" -> rig.machine.dismissSoftNow()
                else -> throw IllegalStateException("Unknown event type: $type")
            }
        }

        for (call in transport.calls.drop(callsBefore)) {
            check(call.path == "/v1/apps/${key.appKey}/decision") { "$where: path ${call.path}" }
            check(call.query["platform"] == key.platform) { "$where: platform" }
            check(call.query["version"] == key.version) { "$where: version" }
            check(call.query["build"] == key.build) { "$where: build ${call.query["build"]} vs ${key.build}" }
            check(call.query["os_version"] == osVersion) { "$where: os_version ${call.query["os_version"]}" }
            check(call.query.keys.all { it in setOf("platform", "version", "build", "os_version") }) { "$where: unexpected query" }
        }
        check(transport.remaining == 0) { "$where: ${transport.remaining} scripted outcome(s) were not consumed" }

        val expect = step.getJSONObject("expect")
        val wantStatus = STATUS[expect.getString("status")] ?: error("$where: unknown status")
        val wantSource = SOURCE[expect.getString("source")] ?: error("$where: unknown source")
        check(decision.status == wantStatus) { "$where: status ${decision.status}, want $wantStatus" }
        check(decision.source == wantSource) { "$where: source ${decision.source}, want $wantSource" }
        check(decision.shouldPrompt == expect.getBoolean("shouldPrompt")) { "$where: shouldPrompt ${decision.shouldPrompt}" }

        if (served.isNotEmpty() && decision.source == DecisionSource.NETWORK && decision.status != DecisionStatus.OK) {
            val last = served.last()
            val block = last.getJSONObject(if (decision.status == DecisionStatus.MAINTENANCE) "maintenance" else "update")
            val title = decision.update?.title ?: decision.maintenance?.title
            val message = decision.update?.message ?: decision.maintenance?.message
            check(title == block.getString("title") && message == block.getString("message")) { "$where: texts differ" }
        }
    }
}
