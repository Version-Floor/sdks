package com.versionfloor

import java.io.File
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FixturesTest {
    private val dir = File(contractDir, "fixtures/responses")
    private val manifest = JSONObject(File(dir, "manifest.json").readText()).getJSONArray("fixtures")

    private fun wire(status: DecisionStatus?) = when (status) {
        null -> "failure"
        DecisionStatus.OK -> "ok"
        DecisionStatus.SOFT_UPDATE -> "soft_update"
        DecisionStatus.FORCE_UPDATE -> "force_update"
        DecisionStatus.MAINTENANCE -> "maintenance"
    }

    @Test
    fun everyFixtureParsesWithTheDeclaredOutcome() {
        val listed = (0 until manifest.length()).map { manifest.getJSONObject(it).getString("file") }
        val onDisk = dir.listFiles { f -> f.name != "manifest.json" && f.extension == "json" }!!.map { it.name }
        assertEquals(onDisk.sorted(), listed.sorted())
        assertTrue(listed.size >= 20)
        for (i in 0 until manifest.length()) {
            val entry = manifest.getJSONObject(i)
            val file = entry.getString("file")
            val parsed = ParsedResponse.parseBody(File(dir, file).readBytes())
            assertEquals(file, entry.getString("client_result"), wire(parsed?.status))
        }
    }

    @Test
    fun hostileUrlsAreNeverAccepted() {
        for (name in listOf("hostile_url_file.json", "hostile_url_intent.json", "hostile_url_javascript.json")) {
            assertNull(name, ParsedResponse.parseBody(File(dir, name).readBytes()))
        }
        val maintenance = ParsedResponse.parseBody(File(dir, "maintenance_hostile_link.json").readBytes())!!
        assertEquals(DecisionStatus.MAINTENANCE, maintenance.status)
        assertNull(maintenance.maintenance!!.link)
    }

    @Test
    fun aCustomStoreHostOnHttpsIsOpenable() {
        val parsed = ParsedResponse.parseBody(File(dir, "force_update_custom_store_host.json").readBytes())!!
        assertTrue(isOpenable(parsed.update!!.storeUrl))
    }

    @Test
    fun theOpenGateAcceptsOnlyAllowedSchemes() {
        for (url in listOf("https://apps.apple.com/app/id1", "HTTPS://example.com", "itms-apps://apps.apple.com/app/id1", "market://details?id=a.b")) {
            assertTrue(url, isOpenable(url))
        }
        for (url in listOf(
            "http://example.com", "javascript:alert(1)", "intent://x#Intent;scheme=a;end", "file:///etc/passwd",
            "data:text/html,x", "content://a/b", "", "example.com", " https://example.com", "https://exa mple.com",
        )) {
            assertFalse(url, isOpenable(url))
        }
    }

    @Test
    fun aBodyOverTheCapIsInvalid() {
        val big = fixtureBytes("ok.json").let { String(it).replace("{", "{\"pad\":\"" + "x".repeat(MAX_BODY_BYTES) + "\",") }
        assertNull(ParsedResponse.parseBody(big.toByteArray()))
        assertNull(ParsedResponse.parseBody(ByteArray(0)))
    }

    @Test
    fun endsAtIsParsedToEpochMillis() {
        assertEquals(1_800_000_000_000, parseIso("2027-01-15T08:00:00Z"))
        assertEquals(1_800_000_000_123, parseIso("2027-01-15T08:00:00.123Z"))
        assertEquals(1_800_000_000_000, parseIso("2027-01-15T10:00:00+02:00"))
        assertNull(parseIso("tomorrow"))
        assertNull(parseIso("2027-13-45T08:00:00Z"))
        assertEquals(parseIso("2027-01-15T08:00:00.123Z"), parseIso(formatIso(1_800_000_000_123)))
    }
}
