package com.midknightltd.returnwitness.data

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * A real answer of the model (25 Nov 2026, seen in a film take): its bold marks have no partner against the words, so
 * plainAnswer keeps them, and the summary showed them. As web.
 */
class PlainDraftTest {
    private fun shown(body: String) = plainDraft(JsonObject(mapOf("body" to JsonPrimitive(body)))).getValue("body").jsonPrimitive.content

    @Test
    fun boldMarksWithoutAPartnerAreDropped() {
        val real = "Expected 8** items were present, but **7 were back. 1 battery charger was missing. A small scratch was noted by the grip, status unsure."
        assertEquals(
            "Expected 8 items were present, but 7 were back. 1 battery charger was missing. A small scratch was noted by the grip, status unsure.",
            shown(real),
        )
        assertEquals("Keep 2 * 3 and {{SHOP}}.", shown("Keep 2 * 3 and {{SHOP}}."))
    }

    /** A real answer (25 Nov 2026): plainAnswer paired a bold mark around one character with a later one. As web. */
    @Test
    fun boldMarksAroundOneCharacterGoWhole() {
        val real = "The return included **8** items expected. **7** items were returned. **1** Battery charger was missing. A **small scratch by the grip** was noted, status uncertain. The return was processed on {{DATE}} at {{SHOP}}."
        assertEquals("The return included 8 items expected. 7 items were returned. 1 Battery charger was missing. A small scratch by the grip was noted, status uncertain. The return was processed on {{DATE}} at {{SHOP}}.", shown(real))
    }
}
