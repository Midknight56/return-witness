package com.midknightltd.returnwitness.ui

import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import com.midknightltd.returnwitness.data.Core
import com.midknightltd.returnwitness.data.beginReturn
import com.midknightltd.returnwitness.data.builtinPacket
import com.midknightltd.returnwitness.data.confirm
import com.midknightltd.returnwitness.data.createShop
import com.midknightltd.returnwitness.data.openRental
import com.midknightltd.returnwitness.data.rentalMarks
import com.midknightltd.returnwitness.data.returnCount
import com.midknightltd.returnwitness.data.saveKit
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.logic.ConfirmedObservation
import com.midknightltd.returnwitness.logic.MarkKind
import com.midknightltd.returnwitness.logic.Part
import com.midknightltd.returnwitness.logic.Phase
import com.midknightltd.returnwitness.logic.TestShared
import com.midknightltd.returnwitness.logic.View
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

// A skip with no earlier count means "not counted", never "0 present". And a mark can be typed with no model.
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w390dp-h1500dp-xxhdpi")
class SkipAndMarksTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @After fun tearDown() = scope.cancel()
    @Before fun setUp() = TestShared.install()

    private fun world(): Core {
        val core = DebugWorld(scope, online = false).core
        runBlocking { core.start() }
        assertTrue(core.createShop("Gear shop", "Starter", "Part"))
        return core
    }

    private fun Core.rentalOf(vararg parts: Pair<String, List<View>>): Pair<String, List<Part>> {
        val rows = parts.map { (label, views) -> Part(newId(), label, 1, null, views) }
        val kit = assertNotNull(saveKit(null, "Set", rows))
        return assertNotNull(openRental(kit.id, "2026-12-01", "", "")).id to kit.parts
    }

    private fun Core.skip(id: String, phase: Phase, part: Part, view: View = View.FRONT) =
        assertNotNull(confirm(id, phase, part.part_id, view, ConfirmedObservation("", "Packed", false, 0), skipped = true))

    private fun Core.count(id: String, phase: Phase, part: Part) =
        assertNotNull(confirm(id, phase, part.part_id, View.FRONT, ConfirmedObservation("", "", true, 1)))

    private fun skippedBothWays(core: Core, vararg labels: String): String {
        val (id, parts) = core.rentalOf(*labels.map { it to listOf(View.FRONT) }.toTypedArray())
        for (phase in listOf(Phase.OUT, Phase.BACK)) {
            if (phase == Phase.BACK) assertTrue(core.beginReturn(id))
            parts.forEach { if (it.label == "Charger") core.skip(id, phase, it) else core.count(id, phase, it) }
        }
        return id
    }

    private fun show(core: Core, screen: Screen) = rule.setContent { ReturnWitnessApp(core, initialScreen = screen) }

    private fun waitForText(text: String) =
        rule.waitUntil(20_000) { rule.onAllNodesWithText(text, substring = true).fetchSemanticsNodes().isNotEmpty() }

    private fun press(text: String) {
        val node = hasText(text, ignoreCase = true) and hasClickAction()
        rule.waitUntil(20_000) { rule.onAllNodes(node).fetchSemanticsNodes().isNotEmpty() }
        rule.onNode(node).performScrollTo().performClick()
    }

    private fun field(label: String) = rule.onNode(hasSetTextAction() and hasContentDescription(label))

    @Test fun aSkippedPartIsNotMissingAndThePacketSaysSkipped() {
        val core = world()
        val id = skippedBothWays(core, "Body", "Charger")
        assertEquals(emptyList(), assertNotNull(core.returnCount(id)).missing)
        val body = assertNotNull(core.builtinPacket(id)).body
        assertTrue("Charger (Out): Skipped" in body, body)
        assertTrue("Charger (Back): Skipped" in body, body)
        assertTrue("Charger: 1 missing" !in body, body)
    }

    @Test fun theMissingScreenNamesTheSkippedPart() {
        val core = world()
        val id = skippedBothWays(core, "Body", "Charger")
        show(core, Screen.Missing(id))
        waitForText("Charger (Back): Skipped")
        rule.onAllNodesWithText("1 missing", substring = true).assertCountEquals(0)
        rule.onAllNodesWithText(S("missing.none")).assertCountEquals(0)
    }

    @Test fun thePairBoardSaysSkippedNotMissing() {
        val core = world()
        val id = skippedBothWays(core, "Charger")
        show(core, Screen.Pairs(id))
        waitForText("Charger")
        rule.waitUntil(20_000) { rule.onAllNodesWithText(S("capture.skipped")).fetchSemanticsNodes().size == 2 }
        rule.onAllNodesWithText("${S("capture.absent")} 0").assertCountEquals(0)
    }

    @Test fun theNextViewStartsAtTheKitCountAfterASkip() {
        val core = world()
        val (id, parts) = core.rentalOf("Charger" to listOf(View.FRONT, View.LABEL))
        core.skip(id, Phase.OUT, parts.single())
        show(core, Screen.Capture(id, Phase.OUT))
        press(S("pair.next"))
        press(S("capture.type"))
        field(S("kit.quantity")).assertTextContains("1")
    }

    @Test fun aTypedMarkIsSavedWithNoModel() {
        val core = world()
        val (id, _) = core.rentalOf("Charger" to listOf(View.FRONT))
        show(core, Screen.Capture(id, Phase.OUT))
        press(S("capture.type"))
        field(S("capture.note")).performScrollTo().performTextInput("Looked over")
        rule.onNode(hasText(S("up.feature_f2_note_marks"), ignoreCase = true) and hasClickAction()).assertExists()
        field(S("capture.marks")).performScrollTo().performTextInput("Dent on the lid")
        // Confirm is pinned under the screen, so it does not scroll.
        rule.onNode(hasText(S("capture.confirm"), ignoreCase = true) and hasClickAction()).performClick()
        rule.waitUntil(20_000) { core.rentalMarks(id).isNotEmpty() }
        val mark = core.rentalMarks(id).single()
        assertEquals("Dent on the lid", mark.text)
        assertEquals(MarkKind.OTHER, mark.kind)
    }
}
