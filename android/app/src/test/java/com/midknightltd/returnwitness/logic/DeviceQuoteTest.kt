package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class DeviceQuoteTest {
    @BeforeTest fun install() = TestShared.install()

    private fun compare(
        note: String, quote: String, kind: String = "other", out: String = "", device: Boolean = true,
    ): JsonArray {
        val answer = buildJsonObject {
            put("same", false)
            putJsonArray("changes") {
                addJsonObject {
                    put("quote", quote)
                    put("kind", kind)
                }
            }
        }
        return assertNotNull(checkF3(answer, note, out, device)).getValue("changes").jsonArray
    }

    private fun noteMarks(note: String, quote: String, kind: String = "other", device: Boolean = true): JsonArray {
        val answer = buildJsonObject {
            putJsonArray("marks") {
                addJsonObject {
                    put("part_label", "Ring")
                    put("text", quote)
                    put("kind", kind)
                }
            }
        }
        return assertNotNull(checkF2(answer, note, listOf("Ring"), device)).getValue("marks").jsonArray
    }

    private fun change(quote: String, kind: String) = buildJsonObject {
        put("quote", quote)
        put("kind", kind)
        put("status", "unsure")
    }

    private fun mark(quote: String, kind: String) = buildJsonObject {
        put("part_label", "Ring")
        put("text", quote)
        put("kind", kind)
        put("needs_pick", false)
    }

    @Test fun dropsLeadingAndFromDeviceQuotes() {
        assertEquals(JsonArray(listOf(change("dent", "dent"))), compare("scratch and dent", "and dent", out = "scratch"))
        assertEquals(JsonArray(listOf(change("Dent", "dent"))), compare("scratch AnD Dent", "AnD Dent"))
        assertEquals(JsonArray(listOf(mark("Dented rim", "dent"))), noteMarks("Ring has a scratch AND Dented rim", "AND Dented rim"))
    }

    @Test fun checksDeviceKinds() {
        val cases = mapOf(
            "dent" to "dent", "dents" to "dent", "dented" to "dent",
            "crack" to "crack", "cracks" to "crack", "cracked" to "crack",
            "scratch" to "scratch", "scratches" to "scratch", "scratched" to "scratch",
            "missing" to "missing_piece",
            "dirt" to "dirt", "dirty" to "dirt", "stain" to "dirt", "stained" to "dirt", "sand" to "dirt",
            "scratch and dent" to "other", "brandy and sandstone" to "other",
            "it was a smudge" to "other", "chip 8 mm on filter ring" to "other", "❌ broken" to "other",
        )
        for ((quote, kind) in cases) {
            assertEquals(JsonArray(listOf(change(quote, kind))), compare(quote, quote), quote)
            assertEquals(JsonArray(listOf(mark(quote, kind))), noteMarks("Ring: $quote", quote), quote)
        }
    }

    @Test fun keepsExplicitKindsAndRejectsScratchWithoutEvidence() {
        assertEquals(JsonArray(listOf(change("dent", "crack"))), compare("and dent", "and dent", "crack"))
        assertEquals(JsonArray(listOf(change("dented rim", "other"))), compare("dented rim", "dented rim", "scratch"))
        assertEquals(JsonArray(listOf(mark("dented rim", "other"))), noteMarks("Ring has a dented rim", "dented rim", "scratch"))
    }

    @Test fun checksOriginalQuotesAndLeavesCloudQuotesAlone() {
        assertTrue(compare("dent", "and dent").isEmpty())
        assertTrue(noteMarks("Ring has a dent", "and dent").isEmpty())
        assertEquals(JsonArray(listOf(change("and dent", "other"))), compare("and dent", "and dent", device = false))
        assertEquals(
            JsonArray(listOf(mark("and dent", "other"))),
            noteMarks("Ring has a scratch and dent", "and dent", device = false),
        )
    }
}
