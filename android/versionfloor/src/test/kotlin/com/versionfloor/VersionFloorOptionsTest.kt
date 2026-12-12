package com.versionfloor

import org.junit.Assert.assertEquals
import org.junit.Test

class VersionFloorOptionsTest {
    @Test
    fun defaultBaseUrlWhenUnset() {
        assertEquals(DEFAULT_BASE_URL, VersionFloorOptions.Builder().build().baseUrl)
    }

    @Test
    fun emptyBaseUrlFallsBackToTheDefault() {
        assertEquals(DEFAULT_BASE_URL, VersionFloorOptions.Builder().baseUrl("").build().baseUrl)
    }

    @Test
    fun explicitBaseUrlIsKept() {
        val options = VersionFloorOptions.Builder().baseUrl("https://check.example.test").build()
        assertEquals("https://check.example.test", options.baseUrl)
    }
}
