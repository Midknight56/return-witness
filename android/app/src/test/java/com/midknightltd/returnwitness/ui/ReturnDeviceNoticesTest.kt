package com.midknightltd.returnwitness.ui

import android.graphics.Bitmap
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.debug.FakeDeviceControl
import com.midknightltd.returnwitness.logic.*
import kotlinx.coroutines.*
import kotlinx.serialization.json.*
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w390dp-h1500dp-xxhdpi")
class ReturnDeviceNoticesTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    private fun row(id: String) = TestShared.cases(TestShared.fixture("ai/device_sweep.json"), "cases")
        .single { it.getValue("id").jsonPrimitive.content == id }

    private fun world(feature: String, raw: String): Core {
        val core = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(online = false, deviceAvailable = true),
            answers = listOf(FakeAnswer(feature, text = raw)), online = false).core
        runBlocking { core.start() }
        assertTrue(core.createShop("Gear shop", "Starter", "Part"))
        return core
    }

    private fun Core.rental(label: String): Pair<String, Part> {
        val kit = assertNotNull(saveKit(null, "Set", listOf(Part(newId(), label, 1, null, listOf(View.FRONT)))))
        return assertNotNull(openRental(kit.id, "2026-12-01", "", "")).id to kit.parts.single()
    }

    private fun press(key: String) {
        val node = hasText(S(key), ignoreCase = true) and hasClickAction()
        rule.waitUntil(20_000) { rule.onAllNodes(node).fetchSemanticsNodes().isNotEmpty() }
        rule.onNode(node).performScrollTo().performClick()
    }

    private fun shows(text: String) {
        try {
            rule.waitUntil(20_000) { rule.onAllNodesWithText(text, substring = false).fetchSemanticsNodes().isNotEmpty() }
        } catch (failure: ComposeTimeoutException) {
            throw AssertionError("Missing text $text\n${rule.onRoot().printToString()}", failure)
        }
    }

    @Test fun aBlankPictureFieldIsShown() {
        val raw = Json.parseToJsonElement(row("rw-picture-02").getValue("raw").jsonPrimitive.content).jsonObject
        val core = world(F1, JsonObject(raw + ("label_text" to JsonPrimitive(5))).toString())
        val picture = Bitmap.createBitmap(32, 32, Bitmap.Config.ARGB_8888)
        val result = assertNotNull(runBlocking { core.pictureProposal("Tripod", picture, picture.byteCount) })
        assertEquals("", result.value.label_text)
        assertEquals("text on white background", result.value.`object`)
        rule.setContent { ProvideAppPalette { ReadNotices(result.notices) } }
        shows("Check the required fields.")
    }

    @Test fun aDroppedNoteMarkIsNamed() {
        val row = row("rw-notemarks-03")
        val core = world(F2, row.getValue("raw").jsonPrimitive.content)
        val (id, _) = core.rental("Lens")
        rule.setContent { ReturnWitnessApp(core, initialScreen = Screen.Capture(id, Phase.OUT)) }
        press("capture.type")
        val note = row.getValue("args").jsonObject.getValue("note").jsonPrimitive.content
        rule.onNode(hasSetTextAction() and hasContentDescription(S("capture.note")))
            .performScrollTo().performTextInput(note)
        press("up.feature_f2_note_marks")
        shows("Left out: zipper broken")
        shows("lens cap missing")
    }

    @Test fun everyDroppedComparisonIsNamed() {
        val row = row("rw-compare-10")
        val core = world(F3, row.getValue("raw").jsonPrimitive.content)
        val (id, part) = core.rental("Camera")
        val args = row.getValue("args").jsonObject
        assertNotNull(core.confirm(id, Phase.OUT, part.part_id, View.FRONT,
            ConfirmedObservation("", args.getValue("out").jsonPrimitive.content, true, 1)))
        assertTrue(core.beginReturn(id))
        assertNotNull(core.confirm(id, Phase.BACK, part.part_id, View.FRONT,
            ConfirmedObservation("", args.getValue("back").jsonPrimitive.content, true, 1)))
        rule.setContent { ReturnWitnessApp(core, initialScreen = Screen.Pairs(id)) }
        press("compare.part")
        shows("Left out: smells of smoke")
        shows("Left out: has sticky buttons")
    }

    @Test fun aRowDroppedFromANormalAnswerIsNotNamed() {
        val core = world(F3, """{"same":false,"changes":[{"quote":"lid has a small scratch","kind":"scratch"}]}""")
        val (id, part) = core.rental("Camera")
        assertNotNull(core.confirm(id, Phase.OUT, part.part_id, View.FRONT,
            ConfirmedObservation("", "small scratch on lid", true, 1)))
        assertTrue(core.beginReturn(id))
        assertNotNull(core.confirm(id, Phase.BACK, part.part_id, View.FRONT,
            ConfirmedObservation("", "lid has a small scratch", true, 1)))
        rule.setContent { ReturnWitnessApp(core, initialScreen = Screen.Pairs(id)) }
        press("compare.part")
        rule.waitForIdle()
        rule.onAllNodesWithText(S("reason.read_left_out"), substring = true).assertCountEquals(0)
    }
}
