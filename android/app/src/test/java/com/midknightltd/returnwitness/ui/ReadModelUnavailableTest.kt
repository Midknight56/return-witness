package com.midknightltd.returnwitness.ui

import android.graphics.Bitmap
import android.net.Uri
import androidx.activity.ComponentActivity
import androidx.activity.compose.LocalActivityResultRegistryOwner
import androidx.activity.result.ActivityResultRegistry
import androidx.activity.result.ActivityResultRegistryOwner
import androidx.activity.result.contract.ActivityResultContract
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.core.app.ActivityOptionsCompat
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.hybridkit.gate.GateState
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.debug.FakeDeviceControl
import com.midknightltd.returnwitness.logic.*
import java.io.File
import kotlinx.coroutines.*
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w390dp-h844dp-xxhdpi")
class ReadModelUnavailableTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    @Before fun install() = TestShared.install()
    @After fun stop() = scope.cancel()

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

    private fun show(screen: (String) -> Screen, returned: Boolean = false, cloud: Boolean = false, checkFails: Boolean = false): DebugWorld {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.DOWNLOADABLE).apply { this.checkFails = checkFails },
            world = FakeWorld(online = cloud, deviceAvailable = false), online = cloud, signedIn = cloud,
            answers = listOf(
                FakeAnswer(F1, text = """{"object":"Tripod","label_text":"","marks":[]}"""),
                FakeAnswer(F5, text = """{"body":"Thank you for renting with us."}"""),
            ))
        val core = world.core
        runBlocking { core.start(); core.gate.refresh() }
        if (checkFails) assertIs<GateState.CheckFailed>(core.gate.state.value)
        else assertIs<GateState.CanDownload>(core.gate.state.value)
        val rental = core.testRental()
        if (cloud) {
            core.answerEligibility(true, "JM")
            core.setCloudHelp(true)
            assertTrue(core.cloudOpen())
        }
        if (returned) {
            val part = assertNotNull(core.rentalKit(rental)).parts.single()
            assertNotNull(core.confirm(rental.id, Phase.OUT, part.part_id, View.FRONT, ConfirmedObservation("", "Clean", true, 1)))
            assertTrue(core.beginReturn(rental.id))
            assertNotNull(core.confirm(rental.id, Phase.BACK, part.part_id, View.FRONT, ConfirmedObservation("", "Small dent", true, 1)))
        }
        rule.setContent {
            CompositionLocalProvider(LocalActivityResultRegistryOwner provides camera) { ReturnWitnessApp(core, screen(rental.id)) }
        }
        return world
    }

    private fun expectDownloadCard() {
        rule.onNodeWithText(S("gate.not_ready")).assertExists()
        rule.onNodeWithText(S("gate.get")).assertIsEnabled()
        rule.onNodeWithText(S("gate.type_it")).assertIsEnabled()
        rule.onNodeWithText(S("gate.use_cloud")).assertDoesNotExist()
    }

    private fun press(key: String) = rule.onNode(hasText(S(key)) and hasClickAction()).performScrollTo().performClick()

    private fun waitFor(matcher: SemanticsMatcher) {
        rule.waitUntil(5_000) {
            rule.waitForIdle()
            rule.onAllNodes(matcher).fetchSemanticsNodes().isNotEmpty()
        }
    }

    @Test fun capturePictureOffersManualAndDownload() {
        val world = show({ Screen.Capture(it, Phase.OUT) })
        rule.onNodeWithText(S("capture.camera")).assertIsEnabled()
        expectDownloadCard()
        assertEquals(DeviceStatus.DOWNLOADABLE, world.device.status)
        rule.onNodeWithTag("model-get").performScrollTo().performClick()
        rule.waitUntil(5_000) {
            rule.waitForIdle()
            world.core.gate.state.value is GateState.Ready
        }
        rule.onNodeWithTag("model-missing").assertDoesNotExist()
    }

    @Config(shadows = [PlainFileUri::class], instrumentedPackages = ["androidx.core.content"])
    @Test fun normalCameraAsksForConsentAndShowsTheCloudAnswer() {
        val world = show({ Screen.Capture(it, Phase.OUT) }, cloud = true)
        rule.onNodeWithTag("model-missing").assertDoesNotExist()
        press("capture.camera")
        waitFor(hasTestTag("up-payload"))
        assertTrue(world.engine.calls.isEmpty())
        rule.onNodeWithTag("up-send").assertIsNotEnabled()
        rule.onNodeWithTag("up-tick").performScrollTo().performClick()
        rule.onNodeWithTag("up-send").performScrollTo().performClick()
        waitFor(hasText(S("chip.cloud")))
        rule.onNodeWithTag("model-missing").assertDoesNotExist()
    }

    @Config(shadows = [PlainFileUri::class], instrumentedPackages = ["androidx.core.content"])
    @Test fun pictureStaysAvailableToConfirmWhenNeitherReaderCanRead() {
        show({ Screen.Capture(it, Phase.OUT) })
        press("capture.camera")
        waitFor(hasText(S("capture.confirm")) and isEnabled())
        rule.onNodeWithText(S("reason.picture_refused")).assertDoesNotExist()
        expectDownloadCard()
    }

    @Config(shadows = [PlainFileUri::class], instrumentedPackages = ["androidx.core.content"])
    @Test fun aPictureTheReadyModelCouldNotUseStillSaysSo() {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(online = false, deviceAvailable = true), online = false,
            answers = listOf(FakeAnswer(F1, side = "ON_DEVICE", text = """{"object":"","label_text":"","marks":[]}""")))
        val core = world.core
        runBlocking { core.start(); core.gate.refresh() }
        val rental = core.testRental()
        rule.setContent {
            CompositionLocalProvider(LocalActivityResultRegistryOwner provides camera) { ReturnWitnessApp(core, Screen.Capture(rental.id, Phase.OUT)) }
        }
        press("capture.camera")
        waitFor(hasText(S("reason.picture_refused")))
        rule.onNodeWithTag("model-missing").assertDoesNotExist()
    }

    @Test fun captureNoteMarksKeepsTheReadButtonWithCloudHelpOn() {
        show({ Screen.Capture(it, Phase.OUT) }, cloud = true)
        press("capture.type")
        val note = rule.onNode(hasSetTextAction() and hasContentDescription(S("capture.note")))
        note.performScrollTo().performTextInput("Small scratch")
        expectDownloadCard()
        press("up.feature_f2_note_marks")
        waitFor(hasText(S("up.feature_f2_note_marks")) and isEnabled())
        rule.onNodeWithText(S("reason.note_refused")).assertDoesNotExist()
        rule.onNodeWithTag("up-payload").assertDoesNotExist()
    }

    @Test fun partCompareKeepsBothButtonsWithCloudHelpOff() {
        show({ Screen.Pairs(it) }, returned = true)
        expectDownloadCard()
        rule.onNodeWithText(S("compare.kit")).assertIsEnabled()
        press("compare.part")
        waitFor(hasText(S("compare.part")) and isEnabled())
        rule.onNodeWithText(S("reason.part_compare_refused")).assertDoesNotExist()
    }

    @Test fun packetSummaryKeepsBothButtonsWithCloudHelpOff() {
        show({ Screen.Packet(it) })
        expectDownloadCard()
        rule.onNodeWithText(S("packet.in_cloud")).assertIsNotEnabled()
        press("packet.on_device")
        waitFor(hasText(S("packet.on_device")) and isEnabled())
        rule.onNodeWithText(S("reason.schema")).assertDoesNotExist()
        rule.onNodeWithTag("model-type").performScrollTo().performClick()
        val closing = rule.onNode(hasSetTextAction() and hasContentDescription(S("packet.closing_note")))
        closing.performScrollTo().performTextInput("Collected this morning.")
        rule.onNode(hasText("Return summary for", substring = true) and
            hasText("Collected this morning.", substring = true)).assertExists()
    }

    @Test fun normalPacketCloudButtonAsksForConsentAndShowsTheCloudAnswer() {
        val world = show({ Screen.Packet(it) }, cloud = true)
        rule.onNodeWithTag("model-missing").assertDoesNotExist()
        rule.onNodeWithText(S("packet.on_device")).assertIsEnabled()
        press("packet.in_cloud")
        waitFor(hasTestTag("up-payload"))
        assertTrue(world.engine.calls.isEmpty())
        rule.onNodeWithTag("up-send").performScrollTo().performClick()
        waitFor(hasText(S("chip.cloud")))
    }

    @Test fun aFailedCheckOffersTypingWithoutBlamingThePicture() {
        show({ Screen.Capture(it, Phase.OUT) }, checkFails = true)
        rule.onNodeWithText("Could not check the on device model. Try again.").assertExists()
        rule.onNodeWithText(S("capture.camera")).assertIsEnabled()
        rule.onNodeWithText(S("reason.picture_refused")).assertDoesNotExist()
        rule.onNodeWithText(S("gate.get")).assertDoesNotExist()
        rule.onNodeWithTag("model-type").assertIsEnabled().performScrollTo().performClick()
        rule.onNode(hasSetTextAction() and hasContentDescription(S("capture.note"))).assertExists()
    }

    @Config(shadows = [PlainFileUri::class], instrumentedPackages = ["androidx.core.content"])
    @Test fun aFailedCheckKeepsTheCloudCameraConsentAndAnswer() {
        val world = show({ Screen.Capture(it, Phase.OUT) }, cloud = true, checkFails = true)
        rule.onNodeWithTag("model-missing").assertDoesNotExist()
        press("capture.camera")
        waitFor(hasTestTag("up-payload"))
        assertTrue(world.engine.calls.isEmpty())
        rule.onNodeWithTag("up-send").assertIsNotEnabled()
        rule.onNodeWithTag("up-tick").performScrollTo().performClick()
        rule.onNodeWithTag("up-send").performScrollTo().performClick()
        waitFor(hasText(S("chip.cloud")))
        rule.onNodeWithTag("model-missing").assertDoesNotExist()
    }
}
