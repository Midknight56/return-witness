package com.midknightltd.returnwitness.ui

import androidx.compose.runtime.Composable
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.ComposeContentTestRule
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.debug.FakeDeviceControl
import com.midknightltd.returnwitness.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.serialization.json.*
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class JudgeWalkTest {
    @get:Rule val rule = createComposeRule()
    private lateinit var walk: JudgeWalk

    @Before fun setUp() {
        TestShared.install()
        walk = JudgeWalk(rule)
    }

    @After fun tearDown() = walk.stop()

    @Test fun judgesNoteTicksCameraBodyWithoutPartChoice() = with(walk) {
        val fixture = TestShared.fixture("ai/note_capture_part.json")
        val labels = fixture.getValue("labels").jsonArray.map { it.jsonPrimitive.content }
        val row = TestShared.cases(fixture, "cases").first()
        val note = row.getValue("note").jsonPrimitive.content
        val answer = buildJsonObject { put("marks", row.getValue("marks")) }
        start(online = true, device = DeviceStatus.AVAILABLE,
            answers = listOf(FakeAnswer("f2_note_marks", text = answer.toString())))
        createKit(labels)
        openRental()
        for (label in labels) {
            see(label)
            press("capture.type")
            press("capture.confirm")
        }
        sign(staff = true)
        sign(staff = false)
        press("common.done")
        press("capture.back_title")
        see(labels.first())
        press("capture.type")
        fill("capture.note", note)
        press("up.feature_f2_note_marks")
        val markTag = "rw-typed-mark-0"
        rule.waitUntil(20_000) { rule.onAllNodesWithTag(markTag).fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag(markTag).assertTextEquals(note).assertIsOn()
        rule.onNodeWithText(S("reason.needs_pick")).assertDoesNotExist()
    }

    @Test fun eightPartsWithOneMissingAndOneUnsureBothSignaturesAndPacket() = with(walk) {
        val markFixture = TestShared.fixture("ai/f2_notes.json").getValue("cases").jsonArray
            .map { it.jsonObject }.first { it.getValue("note").jsonPrimitive.content == "The Grip has a fine scratch." }
        val mark = markFixture.getValue("answer").jsonObject.getValue("marks").jsonArray.single().jsonObject
        val answer = buildJsonObject {
            putJsonArray("marks") {
                add(buildJsonObject {
                    mark.forEach { (key, value) -> put(key, value) }
                    put("part_label", parts.first())
                    put("text", scratch)
                })
            }
        }
        start(online = true, device = DeviceStatus.AVAILABLE, answers = listOf(FakeAnswer("f2_note_marks", text = answer.toString())))
        createKit(parts)
        openRental()
        for (part in parts) {
            see(part)
            press("capture.type")
            if (part == parts.first()) fill("capture.note", part)
            press("capture.confirm")
        }
        sign(staff = true)
        sign(staff = false)
        see(S("sign.both_signed"))
        press("common.done")
        press("capture.back_title")
        val backNote = "${parts.first()}: $scratch"
        for (part in parts) {
            see(part)
            press("capture.type")
            if (part == charger) press("capture.absent")
            if (part == parts.first()) {
                fill("capture.note", backNote)
                press("up.feature_f2_note_marks")
                rule.onNodeWithTag("rw-typed-mark-0").assertExists()
            }
            press("capture.confirm")
        }
        see(S("pair.title"))
        see(backNote)
        press("missing.title")
        see(charger)
        see(missing)
        press("marks.title")
        see(scratch)
        rule.onAllNodes(hasText(S("mark.status.unsure")) and !hasClickAction()).assertCountEquals(1)
        press("sign.back")
        sign(staff = true)
        sign(staff = false)
        see(S("sign.both_signed"))
        press("common.done")
        press("rental.close")
        see(S("packet.title"))
        see(S("packet.unresolved"))
        see(charger)
        see(missing)
        see(scratch)
        rule.onNode(button("rental.close")).assertDoesNotExist()
    }
}

internal class JudgeWalk(val rule: ComposeContentTestRule) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val fixture = TestShared.fixture("returns/r01.json")
    private val kit = fixture.getValue("kit").jsonObject
    private val missingPart = fixture.getValue("expected").jsonObject.getValue("missing").jsonArray.single().jsonObject
    val parts = kit.getValue("parts").jsonArray.map { it.jsonObject.getValue("label").jsonPrimitive.content }
    val charger = missingPart.getValue("label").jsonPrimitive.content
    val missing get() = S("missing.line", "n" to missingPart.getValue("missing").jsonPrimitive.int)
    val scratch = "Small scratch by the grip"
    private val kitName = kit.getValue("name").jsonPrimitive.content

    fun stop() = scope.cancel()

    fun start(online: Boolean, device: DeviceStatus, answers: List<FakeAnswer> = emptyList(), wrap: @Composable (@Composable () -> Unit) -> Unit = { it() }) {
        val core = DebugWorld(scope, device = FakeDeviceControl(device),
            world = FakeWorld(online = online, deviceAvailable = device == DeviceStatus.AVAILABLE),
            answers = answers, online = online).core
        rule.setContent { wrap { ReturnWitnessApp(core) } }
        press("common.next")
        press("common.next")
        press("common.start")
        see(S("shop_setup.starter_kit"))
        fill("shop_setup.shop_name", "Pine Camera")
        press("setup.start")
        rule.onNodeWithTag("home-screen").assertExists()
    }

    fun button(key: String) = hasText(S(key)) and hasClickAction()

    private fun waitFor(node: SemanticsMatcher) {
        try {
            rule.waitUntil(node.description, 20_000) { rule.onAllNodes(node).fetchSemanticsNodes().isNotEmpty() }
        } catch (failure: ComposeTimeoutException) {
            throw AssertionError("${failure.message}\n${rule.onRoot().printToString()}", failure)
        }
    }

    fun press(key: String) {
        val node = button(key)
        waitFor(node and isEnabled())
        val control = rule.onNode(node)
        if (!control.isDisplayed()) control.performScrollTo()
        control.performClick()
    }

    fun see(text: String) {
        val words = hasText(text, ignoreCase = true)
        waitFor(words)
        rule.onAllNodes(words).onFirst().assertExists()
    }

    fun fill(key: String, value: String, index: Int = 0) {
        val field = hasSetTextAction() and hasContentDescription(S(key))
        waitFor(field)
        val input = rule.onAllNodes(field)[index]
        input.performScrollTo().performClick().performTextInput(value)
        input.assert(hasText(value))
    }

    fun createKit(labels: List<String>) {
        press("kits.title")
        press("kits.new")
        fill("kit.name", kitName)
        labels.forEachIndexed { index, label ->
            if (index > 0) press("kit.add_part")
            fill("kit.part_label", label, index)
        }
        press("kit.save")
        see(kitName)
        back()
    }

    fun openRental() {
        press("desk.new_rental")
        val choice = hasText(kitName, substring = true) and hasClickAction()
        waitFor(choice)
        rule.onNode(choice).performScrollTo().performClick()
        press("rental.open")
    }

    fun back() = press("common.back")

    fun sign(staff: Boolean) {
        rule.waitUntil(20_000) { rule.onAllNodes(button("sign.draw")).fetchSemanticsNodes().size == 2 }
        rule.onAllNodes(button("sign.draw"))[if (staff) 0 else 1].performScrollTo().performClick()
        rule.onNodeWithContentDescription(S("sign.draw")).performScrollTo().performTouchInput {
            swipe(centerLeft + center / 2f, centerRight - center / 4f)
        }
        press("sign.done")
        rule.waitUntil(20_000) { rule.onAllNodes(button("sign.draw")).fetchSemanticsNodes().size == 2 }
        // The saved drawing loads in the background and pushes the buttons below it down. Tap on only once it shows.
        val picture = S(if (staff) "sign.staff" else "sign.renter")
        rule.waitUntil(20_000) { rule.onAllNodesWithContentDescription(picture).fetchSemanticsNodes().isNotEmpty() }
        rule.waitForIdle()
    }
}
