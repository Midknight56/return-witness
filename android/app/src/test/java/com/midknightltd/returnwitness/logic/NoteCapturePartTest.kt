package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.*
import kotlin.test.*
import org.junit.runner.RunWith
import org.junit.runners.Parameterized

@RunWith(Parameterized::class)
class NoteCapturePartTest(private val note: String, private val row: JsonObject) {
    @BeforeTest fun install() = TestShared.install()

    @Test fun checksPartOnCaptureCard() {
        val labels = fixture.getValue("labels").jsonArray.map { it.jsonPrimitive.content }
        val marks = row.getValue("marks").jsonArray
        val answer = buildJsonObject { put("marks", marks) }
        val expected = marks.zip(row.getValue("picks").jsonArray).map { (mark, needsPick) ->
            JsonObject(mark.jsonObject + ("needs_pick" to needsPick))
        }
        val checked = checkF2(answer, note, labels, device = true, onScreenLabel = fixture.getValue("onScreen").jsonPrimitive.content)
        assertEquals(JsonArray(expected), checked?.get("marks"))
    }

    companion object {
        private val fixture = TestShared.fixture("ai/note_capture_part.json")

        @JvmStatic
        @Parameterized.Parameters(name = "{index}: {0}")
        fun cases(): List<Array<Any>> = TestShared.cases(fixture, "cases").map { row ->
            arrayOf(row.getValue("note").jsonPrimitive.content, row)
        }
    }
}
