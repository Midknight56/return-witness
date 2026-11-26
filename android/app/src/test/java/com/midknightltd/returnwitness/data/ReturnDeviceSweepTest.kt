package com.midknightltd.returnwitness.data

import com.midknightltd.hybridkit.guard.DirSchemaSource
import com.midknightltd.hybridkit.guard.SchemaGuard
import com.midknightltd.returnwitness.logic.TestShared
import com.midknightltd.returnwitness.logic.checkF1
import com.midknightltd.returnwitness.logic.checkF2
import com.midknightltd.returnwitness.logic.checkF3
import kotlinx.serialization.json.*
import org.junit.Test
import org.junit.Before
import org.junit.runner.RunWith
import org.junit.runners.Parameterized
import java.io.File
import kotlin.test.*

@RunWith(Parameterized::class)
class ReturnDeviceSweepTest(private val id: String, private val row: JsonObject) {
    private val guard = SchemaGuard(DirSchemaSource(File(TestShared.dir, "schemas")))
    private val deviceGuard = deviceReadGuard(DirSchemaSource(File(TestShared.dir, "schemas")))
    private val read = row.getValue("read").jsonPrimitive.content
    private val file = "ai/" + when (read) {
        "picture" -> "f1_picture.schema.json"
        "notemarks" -> "f2_note_marks.schema.json"
        else -> "f3_compare_part.schema.json"
    }
    private val raw = row.getValue("raw").jsonPrimitive.content

    @Before fun installStrings() = TestShared.install()

    @Test fun keepsTheUsableDeviceAnswer() {
        val decoded = assertNotNull(readReturnAnswerShape(guard, file, raw, device = true, deviceGuard = deviceGuard), id)
        val answer = decoded.value
        when (read) {
            "picture" -> {
                val proposal = assertNotNull(checkF1(answer)).getValue("proposal").jsonObject
                assertEquals(labels.getValue(id), proposal.getValue("label_text").jsonPrimitive.content)
                assertFalse("box_2d" in answer)
                val malformed = JsonObject(Json.parseToJsonElement(raw).jsonObject + ("label_text" to JsonPrimitive(5)))
                val partial = assertNotNull(readReturnAnswerShape(guard, file, malformed.toString(),
                    device = true, deviceGuard = deviceGuard))
                assertEquals(JsonNull, partial.value["label_text"])
                assertEquals(listOf("Check the required fields."), partial.notices("marks"))
            }
            "notemarks" -> {
                val args = row.getValue("args").jsonObject
                val note = args.getValue("note").jsonPrimitive.content
                val parts = args.getValue("parts").jsonArray.map { it.jsonPrimitive.content }
                val checked = assertNotNull(checkF2(answer, note, parts, device = true))
                assertEquals("lens cap missing", checked.getValue("marks").jsonArray
                    .single().jsonObject.getValue("text").jsonPrimitive.content)
                assertEquals(listOf("Left out: zipper broken"), decoded.notices("marks"))
                assertTrue(assertNotNull(checkF2(answer, "bag zipper broken", parts, device = true))
                    .getValue("marks").jsonArray.isEmpty())
            }
            else -> {
                val args = row.getValue("args").jsonObject
                val checked = assertNotNull(checkF3(answer, args.getValue("back").jsonPrimitive.content,
                    args.getValue("out").jsonPrimitive.content))
                assertEquals(false, checked.getValue("same").jsonPrimitive.boolean)
                assertTrue(checked.getValue("changes").jsonArray.isEmpty())
                assertEquals(if (id == "rw-compare-05") listOf("Left out: strap torn")
                    else listOf("Left out: smells of smoke", "Left out: has sticky buttons"), decoded.notices("changes"))
            }
        }
    }

    @Test fun stillRefusesTheSameCloudAnswer() {
        assertNull(readReturnAnswerShape(guard, file, raw, device = false, deviceGuard = deviceGuard))
    }

    companion object {
        private val labels = mapOf(
            "rw-picture-02" to "Manfrotto MT055XPRO3",
            "rw-picture-03" to "SONY FE 24-70mm F2.8 GM",
            "rw-picture-06" to "Bosch GLM 50 C",
            "rw-picture-08" to "KAYAK 07",
            "rw-picture-09" to "NO. 12 TENTE 4 PLACES",
        )

        @JvmStatic @Parameterized.Parameters(name = "{0}")
        fun cases(): List<Array<Any>> = TestShared.cases(TestShared.fixture("ai/device_sweep.json"), "cases").map {
            arrayOf(it.getValue("id").jsonPrimitive.content, it)
        }
    }
}
