package com.versionfloor

/** Lets the Java test use a loopback server and the internal reset without seeing either. */
object JavaTestSupport {
    private var server: LoopbackServer? = null

    /** Serves [fixtureName] on every path; returns the base URL. */
    @JvmStatic
    fun serve(fixtureName: String): String {
        val body = fixtureBytes(fixtureName)
        return LoopbackServer { _, _ -> Reply(200, body) }.also { server = it }.baseUrl
    }

    @JvmStatic
    fun tearDown() {
        server?.stop()
        server = null
        VersionFloor.resetForTesting()
    }
}
