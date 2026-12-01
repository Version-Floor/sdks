package dev.versionfloor

import java.io.File
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.Parameterized

@RunWith(Parameterized::class)
class ScenarioRunnerTest(@Suppress("unused") private val id: String, private val scenario: JSONObject) {
    @Test
    fun scenarioPasses() = runScenario(scenario)

    companion object {
        @JvmStatic
        @Parameterized.Parameters(name = "{0}")
        fun scenarios(): List<Array<Any>> =
            loadScenarios(File(contractDir, "scenarios")).map { arrayOf(it.getString("id"), it) }
    }
}

class ScenarioRunnerKitTest {
    private val base = """{"id":"x","request_key":{"app_key":"$TEST_APP_KEY","platform":"android","version":"1"},"os_version":"14","steps":%s}"""

    private fun scenario(steps: String) = JSONObject(base.format(steps))

    @Test
    fun theKitCoversEveryGroup() {
        val scenarios = loadScenarios(File(contractDir, "scenarios"))
        assertTrue(scenarios.size >= 14)
        assertEquals(14, scenarios.map { it.getString("group") }.toSet().size)
    }

    @Test
    fun failsOnAnEmptyDirectory() {
        val dir = kotlin.io.path.createTempDirectory("vf_empty").toFile()
        try {
            assertThrows(IllegalStateException::class.java) { loadScenarios(dir) }
        } finally {
            dir.delete()
        }
    }

    @Test
    fun failsOnAnUnknownEventType() {
        val s = scenario("""[{"at_ms":1,"event":{"type":"teleport"},"network":[],"expect":{"status":"ok","source":"fallback","shouldPrompt":false}}]""")
        assertThrows(IllegalStateException::class.java) { runScenario(s) }
    }

    @Test
    fun failsOnAnUnknownOutcomeType() {
        val s = scenario("""[{"at_ms":1,"event":{"type":"check"},"network":[{"type":"meteor"}],"expect":{"status":"ok","source":"fallback","shouldPrompt":false}}]""")
        assertThrows(IllegalStateException::class.java) { runScenario(s) }
    }

    @Test
    fun failsOnAnUnconsumedOutcome() {
        val s = scenario("""[{"at_ms":1,"event":{"type":"dismiss_soft"},"network":[{"type":"timeout"}],"expect":{"status":"ok","source":"fallback","shouldPrompt":false}}]""")
        assertThrows(IllegalStateException::class.java) { runScenario(s) }
    }

    @Test
    fun failsOnAWrongExpectation() {
        val s = scenario("""[{"at_ms":1,"event":{"type":"check"},"network":[{"type":"timeout"},{"type":"timeout"}],"expect":{"status":"force_update","source":"network","shouldPrompt":true}}]""")
        assertThrows(IllegalStateException::class.java) { runScenario(s) }
    }
}
