package com.midknightltd.returnwitness.data

import android.graphics.Bitmap
import com.midknightltd.hybridkit.ai.KitPrompt
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.debug.FakeDeviceControl
import com.midknightltd.returnwitness.logic.*
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

// A phone model given the raw schema text echoes the schema back instead of answering. The device prompt carries one
// example answer instead, and the schema check in the code still refuses anything that breaks the schema.
@RunWith(RobolectricTestRunner::class)
class DevicePromptTest {
    @Before fun setUp() { TestShared.install(); Shared.clear() }

    private val row = """{"part_label": "Camera body", "text": "scratch on the lens hood", "kind": "scratch"}"""
    private val note = "There is a scratch on the lens hood."

    private fun TestScope.world(feature: String, text: String) =
        DebugWorld(backgroundScope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(online = false, deviceAvailable = true),
            answers = listOf(FakeAnswer(feature, text = text)), online = false)

    private fun assertNoSchemaText(prompt: String) {
        for (piece in listOf("\$schema", "additionalProperties", "\"properties\"", "\"required\"", "\$ref"))
            assertFalse(piece in prompt, "the device prompt holds schema text ($piece):\n$prompt")
        assertTrue("Example answer:" in prompt, "the device prompt holds no example answer:\n$prompt")
    }

    @Test fun theMarksPromptOnThePhoneHasAnExampleAndNoSchema() = runTest {
        val world = world(F2, "{\"marks\": [$row]}")
        assertEquals(listOf("scratch on the lens hood"), world.core.noteMarks(note, listOf("Camera body")).map { it.mark.text })
        assertNoSchemaText(world.engine.calls.single { it.spec.feature == F2 }.prompt)
    }

    @Test fun thePicturePromptOnThePhoneHasAnExampleAndNoSchema() = runTest {
        val world = world(F1, """{"object": "black camera body", "label_text": "", "marks": []}""")
        val picture = Bitmap.createBitmap(4, 4, Bitmap.Config.ARGB_8888)
        assertNotNull(world.core.pictureProposal("Camera body", picture, picture.byteCount))
        assertNoSchemaText(world.engine.calls.first { it.spec.feature == F1 }.prompt)
    }

    @Test fun theCompareAndPacketPromptsOnThePhoneHaveAnExampleAndNoSchema() {
        for (id in listOf(F3, F5)) assertNoSchemaText(devicePrompt(id, KitPrompt("Facts: none")).text)
    }

    @Test fun everyExampleAnswerPassesItsOwnSchema() = runTest {
        val core = world(F2, "").core
        for (id in listOf(F1, F2, F3, F5)) {
            val example = devicePrompt(id, KitPrompt("")).text.substringAfter("Example answer:").lineSequence().first().trim()
            val result = core.guard.check("ai/${schemaFile(id)}.schema.json", Json.parseToJsonElement(example))
            assertTrue(result.ok, "$id example breaks its schema: $example ${result.errors}")
        }
    }

    @Test fun anEchoedSchemaIsStillRefused() = runTest {
        val schema = Shared.text("schemas/ai/f2_note_marks.schema.json")
        assertEquals(emptyList(), world(F2, "```json\n$schema\n```").core.noteMarks(note, listOf("Camera body")))
    }

    // The Pixel's own packet answers (25 Nov 2026, probe log). After an example that read "2 parts checked. 1 new mark"
    // it counted the marks itself ("2 marks"), a number the records do not hold, and the summary was refused. After an
    // example of facts and their answer, shown before the real facts, it said only what the records say.
    private val afterCountExample = """```json
{
"body": "Returned to {{SHOP}} on {{DATE}}. 1 expected, 1 out, 1 back. 2 marks: Small scratch on the top left corner (unsure), a new scratch on the lens hood (unsure)."
}
```"""
    private val afterFactsExample = """```json
{
"body": "Returned to {{SHOP}} on {{DATE}}. Expected: 1. Out: 1. Back: 1. Unsure mark: Small scratch on the top left corner, a new scratch on the lens hood."
}
```"""

    /** One part out and back, with the two unsure marks the Pixel's rental held. */
    private suspend fun Core.markedReturn(): String {
        assertTrue(createShop("Pine Camera", "Starter kit", "Camera body"))
        val kit = assertNotNull(saveKit(null, "Set", listOf(Part(newId(), "Camera body", 1, null, listOf(View.FRONT)))))
        val rental = assertNotNull(openRental(kit.id, "2026-12-01", "", ""))
        val part = kit.parts.single().part_id
        assertNotNull(confirm(rental.id, Phase.OUT, part, View.FRONT, ConfirmedObservation("", "", true, 1)))
        assertTrue(beginReturn(rental.id))
        val marks = listOf("Small scratch on the top left corner", "a new scratch on the lens hood").map { ProposedMark(it, MarkKind.SCRATCH) }
        assertNotNull(confirm(rental.id, Phase.BACK, part, View.FRONT, ConfirmedObservation("", "", true, 1), marks = marks))
        return rental.id
    }

    private suspend fun TestScope.packet(vararg answers: FakeAnswer): PacketSummary {
        val core = DebugWorld(backgroundScope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(online = false, deviceAvailable = true), answers = answers.toList(), online = false).core
        core.start()
        val id = core.markedReturn()
        return assertNotNull(core.writePacket(id, deviceOnly = true))
    }

    @Test fun thePhonesPacketSummaryIsWritten() = runTest {
        val summary = packet(FakeAnswer(F5, match = "Example facts:", text = afterFactsExample), FakeAnswer(F5, text = afterCountExample))
        assertEquals("model", summary.source, "${summary.reason}: ${summary.body}")
        assertTrue("Expected: 1. Out: 1. Back: 1." in summary.body, summary.body)
        assertTrue(summary.body.startsWith("Returned to Pine Camera on "), summary.body)
    }

    @Test fun theNumberCheckStays() = runTest {
        assertEquals("number", packet(FakeAnswer(F5, text = afterCountExample)).reason)
    }

    @Test fun theExampleStandsBeforeTheFactsAndItsNumbersAreNoRealCount() {
        val prompt = devicePrompt(F5, KitPrompt("Write a summary.\n\nFacts: {\"counts\":1}")).text
        assertTrue(prompt.indexOf("Example answer:") < prompt.indexOf("Facts: {\"counts\":1}"), prompt)
        assertTrue(prompt.endsWith("Facts: {\"counts\":1}"), prompt)
        val example = prompt.substringAfter("Example answer:").lineSequence().first()
        val numbers = Regex("[0-9]+").findAll(example).map { it.value.toInt() }.toList()
        assertTrue(numbers.isNotEmpty() && numbers.all { it >= 50 }, "$numbers")
    }

    @Test fun aSummaryThatRepeatsTheExampleIsRefused() = runTest {
        val echoed = devicePrompt(F5, KitPrompt("")).text.substringAfter("Example answer:").lineSequence().first().trim()
        assertEquals("builtin", packet(FakeAnswer(F5, text = echoed)).source)
        // The example's mark with the real counts: no record holds it.
        val borrowed = """{"body":"Returned to {{SHOP}} on {{DATE}}. Expected: 1. Out: 1. Back: 1. Unsure mark: a torn strap."}"""
        assertEquals("builtin", packet(FakeAnswer(F5, text = borrowed)).source)
    }

    private fun schemaFile(id: String) = if (id == F3) "f3_compare_part" else id
}
