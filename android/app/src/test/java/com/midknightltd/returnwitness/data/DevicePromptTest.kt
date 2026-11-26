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
        val prompt = world.engine.calls.first { it.spec.feature == F1 }.prompt
        assertNoSchemaText(prompt)
        assertContains(prompt, """Always set "marks" to []""")
        assertFalse("scratch" in prompt)
    }

    @Test fun aBlankPictureDoesNotYieldAProposal() = runTest {
        val world = world(F1, """{"object":"white background","label_text":"none","marks":[]}""")
        val picture = Bitmap.createBitmap(4, 4, Bitmap.Config.ARGB_8888)
        assertNull(world.core.pictureProposal("Camera body", picture, picture.byteCount))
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

    @Test fun thePhoneUsesOnlyTheClosingSentence() = runTest {
        val closing = "Thank you for renting with us."
        val world = world(F5, """{"body":"$closing"}""")
        val core = world.core
        core.start()
        val rental = core.testRental()
        val summary = assertNotNull(core.writePacket(rental.id, deviceOnly = true))
        assertEquals("model", summary.source)
        assertEquals("${assertNotNull(core.builtinPacket(rental.id)).body}\n$closing", summary.body)
        val prompt = world.engine.calls.single { it.spec.feature == F5 }.prompt
        assertNoSchemaText(prompt)
        assertContains(prompt, closing)
        assertFalse("Facts:" in prompt)
        assertFalse("{{SHOP}}" in prompt)
    }

    private fun schemaFile(id: String) = if (id == F3) "f3_compare_part" else id
}
