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

    @Test fun deviceMarksOnlyKeepQuotesThatMayReportDamage() {
        val sweep = TestShared.fixture("ai/sweep_checks.json")
        for (row in TestShared.cases(sweep, "device_notes")) {
            val note = row.text("note")
            val label = "Camera body"
            val scratchKind = row["scratch_kind"]?.jsonPrimitive?.content
            val deviceKind = row["device_kind"]?.jsonPrimitive?.content
            val kind = if (scratchKind != null) "scratch" else "other"
            val mark = buildJsonObject {
                put("text", note)
                put("kind", kind)
                put("part_label", label)
            }
            val answer = buildJsonObject { put("marks", JsonArray(listOf(mark))) }
            val expected = if (row.getValue("keep").jsonPrimitive.boolean) listOf(JsonObject(mark + mapOf(
                "kind" to JsonPrimitive(deviceKind ?: scratchKind ?: kind), "needs_pick" to JsonPrimitive(false),
            ))) else emptyList()
            assertEquals(JsonArray(expected),
                checkF2(answer, note, listOf(label), device = true, onScreenLabel = label)?.get("marks"), note)
            val nonDevice = checkF2(answer, note, listOf(label))?.get("marks")?.jsonArray?.single()
            assertEquals(JsonPrimitive(kind), nonDevice?.jsonObject?.get("kind"), note)
        }
    }

    @Test fun deviceComparisonsKeepNewDamageAndCheckTheChangeKind() {
        val sweep = TestShared.fixture("ai/sweep_checks.json")
        for (row in TestShared.cases(sweep, "device_comparisons")) {
            val out = row.text("out")
            val back = row.text("back")
            val quote = row["quote"]?.jsonPrimitive?.content ?: back
            val kind = row.getValue("kind").jsonPrimitive.contentOrNull
            val change = buildJsonObject {
                put("quote", quote)
                put("kind", "scratch")
            }
            val answer = buildJsonObject {
                put("same", false)
                put("changes", JsonArray(listOf(change)))
            }
            val checked = assertNotNull(checkF3(answer, back, out, device = true), back)
            val expected = if (kind == null) emptyList() else listOf(
                JsonObject(change + mapOf("kind" to JsonPrimitive(kind), "status" to JsonPrimitive("unsure"))),
            )
            val same = row["same"]?.jsonPrimitive?.boolean ?: (kind == null)
            assertEquals(JsonPrimitive(same), checked["same"], back)
            assertEquals(JsonArray(expected), checked["changes"], back)
            val nonDevice = assertNotNull(checkF3(answer, back, out), back)
            assertEquals(JsonArray(listOf(JsonObject(change + ("status" to JsonPrimitive("unsure"))))),
                nonDevice["changes"], back)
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
