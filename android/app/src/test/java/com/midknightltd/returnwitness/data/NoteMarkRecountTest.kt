package com.midknightltd.returnwitness.data

import com.midknightltd.hybridkit.guard.DirSchemaSource
import com.midknightltd.hybridkit.guard.SchemaGuard
import com.midknightltd.returnwitness.logic.TestShared
import com.midknightltd.returnwitness.logic.checkF2
import java.io.File
import kotlinx.serialization.json.*
import org.junit.Before
import org.junit.Test
import kotlin.test.*

class NoteMarkRecountTest {
    private val source = DirSchemaSource(File(TestShared.dir, "schemas"))
    private val guard = SchemaGuard(source)
    private val deviceGuard = deviceReadGuard(source)
    private val cases = TestShared.cases(TestShared.fixture("ai/note_mark_recount.json"), "cases")
    private val cleanNote = cases.single { it.text("id") == "rw-notemarks-04" }
    private val dentNote = cases.single { it.text("id") == "rw-notemarks-10" }

    @Before fun installStrings() = TestShared.install()

    private fun JsonObject.text(key: String) = getValue(key).jsonPrimitive.content

    private fun decode(raw: String) = assertNotNull(readReturnAnswerShape(
        guard, "ai/f2_note_marks.schema.json", raw, device = true, deviceGuard = deviceGuard,
    )).value

    private fun check(answer: JsonObject, note: String, row: JsonObject, device: Boolean = true): JsonArray {
        val parts = row.getValue("parts").jsonArray.map { it.jsonPrimitive.content }
        return assertNotNull(checkF2(answer, note, parts, device)).getValue("marks").jsonArray
    }

    @Test fun recordedCleanAnswersHaveNoDeviceMarks() {
        val note = cleanNote.text("note")
        val after = decode(cleanNote.text("after"))
        val outsideDevice = check(after, note, cleanNote, device = false)
        assertEquals(note, outsideDevice.single().jsonObject.text("text"))
        assertEquals(JsonArray(emptyList()), check(decode(cleanNote.text("before")), note, cleanNote))
        assertEquals(JsonArray(emptyList()), check(after, note, cleanNote))
    }

    @Test fun dropsTheCleanQuoteAndKeepsADentAndAMissingCap() {
        val missing = Json.parseToJsonElement("""{"part_label":"Lens","text":"no lens cap","kind":"missing_piece"}""")
        val rows = decode(cleanNote.text("after")).getValue("marks").jsonArray +
            decode(dentNote.text("after")).getValue("marks").jsonArray + missing
        val note = "${cleanNote.text("note")}. ${dentNote.text("note")} Also no lens cap."
        val checked = check(buildJsonObject { put("marks", JsonArray(rows)) }, note, dentNote)
        val expected = JsonArray(rows.drop(1).map { JsonObject(it.jsonObject + ("needs_pick" to JsonPrimitive(false))) })
        assertEquals(expected, checked)
    }
}
