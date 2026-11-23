package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class CloudBodyTest {
    private val privateFields = run {
        TestShared.install()
        (Shared.element("tables/device_only.json").jsonArray.map { it.jsonPrimitive.content } +
            listOf("signature_extra", "photo", "image_data")).associateWith { JsonPrimitive("private-$it") }
    }

    @Test fun kitBodyContainsOnlyConfirmedNotesAndPartIds() {
        val part = buildJsonObject {
            put("part_id", "plate")
            put("out", JsonArray(listOf(JsonPrimitive("Clean"))))
            put("back", JsonArray(listOf(JsonPrimitive("Small dent"))))
        }
        val allowed = buildJsonObject { put("parts", JsonArray(listOf(part))) }
        val input = JsonObject(privateFields + ("parts" to JsonArray(listOf(JsonObject(privateFields + part)))))
        assertPrivateFieldsRemoved(allowed, cloudBody("F4", input))
    }

    @Test fun packetBodyContainsOnlyFactsEvenInsideNestedObjects() {
        val allowed = TestShared.fixture("ai/f5_facts.json").obj("facts")
        val counts = JsonObject(privateFields + allowed.obj("counts"))
        val input = JsonObject(privateFields + allowed + mapOf(
            "counts" to counts,
            "missing" to JsonArray(allowed.getValue("missing").jsonArray.map { JsonObject(privateFields + it.jsonObject) }),
            "marks" to JsonArray(allowed.getValue("marks").jsonArray.map { JsonObject(privateFields + it.jsonObject) }),
        ))
        assertPrivateFieldsRemoved(allowed, cloudBody("F5", input))
        for (value in listOf(JsonPrimitive(-1), JsonPrimitive(1.5), JsonPrimitive("1"), JsonPrimitive(9007199254740992L))) {
            val invalid = JsonObject(input + ("counts" to JsonObject(counts + ("out" to value))))
            assertFailsWith<IllegalArgumentException> { cloudBody("F5", invalid) }
        }
    }

    @Test fun pictureBodyRequiresExplicitBooleanConsent() {
        val allowed = buildJsonObject { put("part_label", "Plate"); put("image", "sample-image") }
        val input = privateFields + allowed
        assertFailsWith<IllegalArgumentException> { cloudBody("F1", JsonObject(input)) }
        for (value in listOf(JsonPrimitive(false), JsonPrimitive("true"), JsonNull)) {
            assertFailsWith<IllegalArgumentException> { cloudBody("F1", JsonObject(input + ("consent" to value))) }
        }
        assertEquals(allowed, cloudBody("F1", JsonObject(input + ("consent" to JsonPrimitive(true)))))
    }

    private fun assertPrivateFieldsRemoved(expected: JsonObject, actual: JsonObject) {
        assertEquals(expected, actual)
        for ((key, value) in privateFields) {
            assertFalse(actual.toString().contains(JsonPrimitive(key).toString()), key)
            assertFalse(actual.toString().contains(value.toString()), key)
        }
    }
}
