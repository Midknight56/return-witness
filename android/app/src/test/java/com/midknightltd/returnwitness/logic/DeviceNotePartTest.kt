package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class DeviceNotePartTest {
    private val kitLabels = listOf("Camera body", "Lens")

    @BeforeTest fun install() = TestShared.install()

    @Test fun usesOnlyPartForUnknownLabel() {
        checkPart(listOf("Camera body"), "Camera body", "Small scratch", "Camera body", false)
    }

    @Test fun usesCaptureCardWhenQuoteNamesNoPart() {
        checkPart(kitLabels, "Lens", "Small scratch", "Lens", false)
    }

    @Test fun asksWhenSeveralPartsHaveNoCaptureCard() {
        checkPart(kitLabels, null, "Small scratch", "Grip", true)
    }

    @Test fun asksWhenQuoteNamesADifferentPart() {
        checkPart(kitLabels, "Lens", "Small scratch on the Camera body", "Grip", true)
    }

    private fun checkPart(labels: List<String>, card: String?, quote: String, part: String, pick: Boolean) {
        val reported = buildJsonObject {
            put("part_label", "Grip")
            put("text", quote)
            put("kind", "scratch")
        }
        val answer = buildJsonObject { put("marks", JsonArray(listOf(reported))) }
        val expected = JsonObject(reported + mapOf(
            "part_label" to JsonPrimitive(part),
            "needs_pick" to JsonPrimitive(pick),
        ))
        val checked = checkF2(answer, quote, labels, device = true, onScreenLabel = card)
        assertEquals(JsonArray(listOf(expected)), checked?.get("marks"))
    }
}
