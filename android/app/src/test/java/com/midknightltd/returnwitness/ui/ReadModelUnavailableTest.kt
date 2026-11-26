package com.midknightltd.returnwitness.ui

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.hybridkit.gate.GateState
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.debug.FakeDeviceControl
import com.midknightltd.returnwitness.logic.*
import kotlinx.coroutines.*
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w390dp-h844dp-xxhdpi")
class ReadModelUnavailableTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    @Before fun install() = TestShared.install()
    @After fun stop() = scope.cancel()

    private fun show(screen: (String) -> Screen, returned: Boolean = false) {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.DOWNLOADABLE),
            world = FakeWorld(online = false, deviceAvailable = false), online = false)
        val core = world.core
        runBlocking { core.start(); core.gate.refresh() }
        assertIs<GateState.CanDownload>(core.gate.state.value)
        val rental = core.testRental()
        if (returned) {
            val part = assertNotNull(core.rentalKit(rental)).parts.single()
            assertNotNull(core.confirm(rental.id, Phase.OUT, part.part_id, View.FRONT, ConfirmedObservation("", "Clean", true, 1)))
            assertTrue(core.beginReturn(rental.id))
            assertNotNull(core.confirm(rental.id, Phase.BACK, part.part_id, View.FRONT, ConfirmedObservation("", "Small dent", true, 1)))
        }
        rule.setContent { ReturnWitnessApp(core, screen(rental.id)) }
    }

    private fun expectDownloadCard() {
        rule.onNodeWithText(S("gate.not_ready")).assertExists()
        rule.onNodeWithText(S("gate.get")).assertIsEnabled()
        rule.onNodeWithText(S("gate.type_it")).assertIsEnabled()
        rule.onNodeWithText(S("gate.use_cloud")).assertDoesNotExist()
    }

    @Test fun capturePictureOffersManualAndDownload() {
        show({ Screen.Capture(it, Phase.OUT) })
        expectDownloadCard()
        rule.onNodeWithTag("model-get").performScrollTo().performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("model-get").fetchSemanticsNodes().isEmpty() }
    }

    @Test fun captureNoteMarksExplainsUnavailableRead() {
        show({ Screen.Capture(it, Phase.OUT) })
        rule.onNodeWithText(S("capture.type")).performClick()
        val note = rule.onNode(hasSetTextAction() and hasContentDescription(S("capture.note")))
        note.performScrollTo().performTextInput("Small scratch")
        rule.onNodeWithText(S("up.feature_f2_note_marks")).assertIsNotEnabled()
        rule.onNodeWithText(S("reason.note_refused")).assertDoesNotExist()
        expectDownloadCard()
    }

    @Test fun compareOffersManualAndDownload() {
        show({ Screen.Pairs(it) }, returned = true)
        expectDownloadCard()
        rule.onNodeWithText(S("compare.part")).assertIsNotEnabled()
    }

    @Test fun packetSummaryOffersManualAndDownload() {
        show({ Screen.Packet(it) })
        expectDownloadCard()
        rule.onNodeWithTag("model-type").performScrollTo().performClick()
        val closing = rule.onNode(hasSetTextAction() and hasContentDescription(S("packet.closing_note")))
        closing.performScrollTo().performTextInput("Collected this morning.")
        rule.onNode(hasText("Return summary for", substring = true) and
            hasText("Collected this morning.", substring = true)).assertExists()
    }
}
