package com.midknightltd.returnwitness.ui

import android.graphics.Bitmap
import android.net.Uri
import androidx.activity.compose.LocalActivityResultRegistryOwner
import androidx.activity.result.ActivityResultRegistry
import androidx.activity.result.ActivityResultRegistryOwner
import androidx.activity.result.contract.ActivityResultContract
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.core.app.ActivityOptionsCompat
import androidx.core.content.FileProvider
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.returnwitness.data.Core
import com.midknightltd.returnwitness.data.beginReturn
import com.midknightltd.returnwitness.data.confirm
import com.midknightltd.returnwitness.data.createShop
import com.midknightltd.returnwitness.data.openRental
import com.midknightltd.returnwitness.data.saveKit
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.debug.FakeDeviceControl
import com.midknightltd.returnwitness.logic.ConfirmedObservation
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
import org.robolectric.annotation.GraphicsMode
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import java.io.File
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

// The web names the side that answered ("On this device", "In the cloud") after a picture reading, marks found in a
// note, a part comparison and a written summary. Android showed it only on the model screen.
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w390dp-h1500dp-xxhdpi")
class SideChipTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @After fun tearDown() = scope.cancel()
    @Before fun setUp() = TestShared.install()

    private fun world(vararg answers: Pair<String, String>): Core {
        val core = DebugWorld(
            scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(online = false, deviceAvailable = true),
            answers = answers.map { FakeAnswer(feature = it.first, text = it.second) }, online = false,
        ).core
        runBlocking { core.start() }
        assertTrue(core.createShop("Gear shop", "Starter", "Part"))
        return core
    }

    private fun Core.rental(): Pair<String, Part> {
        val kit = assertNotNull(saveKit(null, "Set", listOf(Part(newId(), "Charger", 1, null, listOf(View.FRONT)))))
        return assertNotNull(openRental(kit.id, "2026-12-01", "", "")).id to kit.parts.single()
    }

    /** A camera that takes a picture at once: the app's own file gets a small picture. */
    private val camera = object : ActivityResultRegistryOwner {
        override val activityResultRegistry = object : ActivityResultRegistry() {
            override fun <I, O> onLaunch(requestCode: Int, contract: ActivityResultContract<I, O>, input: I, options: ActivityOptionsCompat?) {
                File((input as Uri).path!!).outputStream().use {
                    Bitmap.createBitmap(32, 32, Bitmap.Config.ARGB_8888).compress(Bitmap.CompressFormat.JPEG, 90, it)
                }
                dispatchResult(requestCode, true)
            }
        }
    }

    private fun show(core: Core, screen: Screen) = rule.setContent {
        CompositionLocalProvider(LocalActivityResultRegistryOwner provides camera) { ReturnWitnessApp(core, initialScreen = screen) }
    }

    private fun press(key: String) {
        val node = hasText(S(key), ignoreCase = true) and hasClickAction()
        rule.waitUntil(20_000) { rule.onAllNodes(node).fetchSemanticsNodes().isNotEmpty() }
        rule.onNode(node).performScrollTo().performClick()
    }

    private fun chipShows() {
        rule.waitUntil(20_000) { rule.onAllNodesWithText(S("chip.device")).fetchSemanticsNodes().isNotEmpty() }
        rule.onAllNodesWithText(S("chip.device")).assertCountEquals(1)
    }

    // The real file sharing helper does not work on a Windows test machine, so this one test names the file itself.
    @Config(qualifiers = "w390dp-h1500dp-xxhdpi", shadows = [PlainFileUri::class], instrumentedPackages = ["androidx.core.content"])
    @Test fun aDevicePictureShowsTheLabelAndSideWithoutMarks() {
        val core = world("f1_picture" to """{"object":"Charger","label_text":"AC-12","marks":[{"text":"Small scratch on top left","kind":"scratch"}]}""")
        val (id, _) = core.rental()
        show(core, Screen.Capture(id, Phase.OUT))
        press("capture.camera")
        chipShows()
        rule.onAllNodesWithText("AC-12").assertCountEquals(1)
        rule.onAllNodesWithText("Small scratch on top left").assertCountEquals(0)
    }

    @Test fun marksFoundInANoteNameTheSide() {
        val core = world("f2_note_marks" to """{"marks":[{"part_label":"Charger","text":"new dent","kind":"dent"}]}""")
        val (id, _) = core.rental()
        show(core, Screen.Capture(id, Phase.OUT))
        press("capture.type")
        rule.onNode(hasSetTextAction() and hasContentDescription(S("capture.note"))).performScrollTo().performTextInput("a new dent")
        press("up.feature_f2_note_marks")
        chipShows()
    }

    @Test fun aPartComparisonNamesTheSide() {
        val core = world("f3_compare_part" to """{"same":true,"changes":[]}""")
        val (id, part) = core.rental()
        assertNotNull(core.confirm(id, Phase.OUT, part.part_id, View.FRONT, ConfirmedObservation("", "clean", true, 1)))
        assertTrue(core.beginReturn(id))
        assertNotNull(core.confirm(id, Phase.BACK, part.part_id, View.FRONT, ConfirmedObservation("", "clean", true, 1)))
        show(core, Screen.Pairs(id))
        press("compare.part")
        chipShows()
    }

    @Test fun aSummaryTheModelWroteNamesTheSide() {
        val core = world("f5_packet" to """{"body":"Thank you for renting with us."}""")
        val (id, _) = core.rental()
        show(core, Screen.Packet(id))
        press("packet.on_device")
        chipShows()
    }

    @Test fun noAnswerShowsNoChip() {
        val core = world("f2_note_marks" to "not an answer")
        val (id, _) = core.rental()
        show(core, Screen.Capture(id, Phase.OUT))
        press("capture.type")
        rule.onNode(hasSetTextAction() and hasContentDescription(S("capture.note"))).performScrollTo().performTextInput("a new dent")
        press("up.feature_f2_note_marks")
        rule.waitUntil(20_000) { rule.onAllNodesWithText(S("reason.note_refused")).fetchSemanticsNodes().isNotEmpty() }
        rule.onAllNodesWithText(S("chip.device")).assertCountEquals(0)
    }
}

@Implements(FileProvider::class)
class PlainFileUri {
    companion object {
        @JvmStatic @Implementation
        fun getUriForFile(context: android.content.Context, authority: String, file: File): Uri = Uri.fromFile(file)
    }
}
