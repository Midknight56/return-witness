package com.midknightltd.returnwitness.data

import com.midknightltd.returnwitness.logic.Shared
import com.midknightltd.returnwitness.logic.TestShared
import com.midknightltd.returnwitness.logic.checkF5
import kotlinx.serialization.json.*
import org.junit.Before
import org.junit.Assert.assertEquals
import org.junit.Test

class PlainDraftTest {
    @Before fun setUp() { TestShared.install(); Shared.clear() }

    private fun assertRefused(body: String) {
        val fixture = TestShared.fixture("ai/recorded_device_answers.json")
        val facts = fixture.getValue("facts").jsonObject
        val slots = fixture.getValue("slots").jsonObject
        val basic = checkF5(null, facts, slots)
        val answer = buildJsonObject { put("body", body) }
        assertEquals(basic.copy(reason = "wording"), checkF5(answer, facts, slots))
    }

    @Test
    fun unmatchedBoldMarksAreRefused() {
        val real = "Expected 8** items were present, but **7 were back. 1 battery charger was missing. A small scratch was noted by the grip, status unsure."
        assertRefused(real)
    }

    /** A real answer (25 Nov 2026): plainAnswer paired a bold mark around one character with a later one. As web. */
    @Test
    fun boldCountsAreRefused() {
        val real = "The return included **8** items expected. **7** items were returned. **1** Battery charger was missing. A **small scratch by the grip** was noted, status uncertain. The return was processed on {{DATE}} at {{SHOP}}."
        assertRefused(real)
    }
}
