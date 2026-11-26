package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class AiSweepTest {
    @BeforeTest fun install() = TestShared.install()

    @Test fun notePartMustBeNamed() {
        val sweep = TestShared.fixture("ai/sweep_checks.json")
        for (row in TestShared.cases(sweep, "notes")) {
            val note = row.text("note")
            val answer = buildJsonObject { put("marks", row.getValue("marks")) }
            val labels = listOf("Camera body", "Lens", "Tripod", "Bag")
            val actual = assertNotNull(checkF2(answer, note, labels, device = true)).getValue("marks").jsonArray
            val expected = row.getValue("marks").jsonArray.zip(row.getValue("picks").jsonArray).map { (mark, needsPick) ->
                JsonObject(mark.jsonObject + ("needs_pick" to needsPick))
            }
            assertEquals(JsonArray(expected), actual, note)
        }
    }

    @Test fun comparisonMustShowAnActualChange() {
        val sweep = TestShared.fixture("ai/sweep_checks.json")
        for (row in TestShared.cases(sweep, "comparisons")) {
            val out = row.text("out")
            val back = row.text("back")
            val answer = row.obj("answer")
            val keep = row.getValue("keep")
            val expected = if (keep == JsonNull) null else buildJsonObject {
                put("same", keep.jsonArray.isEmpty())
                put("changes", JsonArray(keep.jsonArray.map { index ->
                    val change = answer.getValue("changes").jsonArray[index.jsonPrimitive.int].jsonObject
                    JsonObject(change + ("status" to JsonPrimitive("unsure")))
                }))
            }
            assertEquals(expected, checkF3(answer, back, out), "$out -> $back")
        }
    }

    @Test fun kitComparisonDoesNotShowSpellingCorrections() {
        val row = TestShared.cases(TestShared.fixture("ai/sweep_checks.json"), "comparisons")[1]
        val part = PartNotes("stand", listOf(row.text("out")), listOf(row.text("back")))
        val model = JsonObject(row.obj("answer") + ("part_id" to JsonPrimitive(part.part_id)))
        val answer = buildJsonObject { put("parts", JsonArray(listOf(model))) }
        val empty = buildJsonObject { put("parts", JsonArray(emptyList())) }
        val checked = checkF4(answer, listOf(part), empty).getValue("parts").jsonArray.single().jsonObject
        assertEquals(JsonPrimitive(true), checked["same"])
        assertEquals(JsonArray(emptyList()), checked["changes"])
    }

    @Test fun placeholderLabelsAndBlankPictures() {
        for (row in TestShared.cases(TestShared.fixture("ai/sweep_checks.json"), "pictures")) {
            val answer = row.obj("answer")
            val proposal = assertNotNull(checkF1(answer)).obj("proposal")
            assertEquals(row.text("object"), proposal.text("object"), answer.toString())
            assertEquals(row.text("label"), proposal.text("label_text"), answer.toString())
        }
    }
}
