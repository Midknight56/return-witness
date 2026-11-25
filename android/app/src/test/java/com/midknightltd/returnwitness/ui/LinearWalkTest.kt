package com.midknightltd.returnwitness.ui

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.net.Uri
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalRippleConfiguration
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.sp
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.ext.junit.rules.ActivityScenarioRule
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.hybridkit.preview.Attachment
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.hybridkit.queue.CloudJob
import com.midknightltd.hybridkit.queue.JobStatus
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.debug.FakeDeviceControl
import com.midknightltd.returnwitness.logic.*
import java.io.ByteArrayOutputStream
import java.io.File
import java.time.LocalDate
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class LinearWalkTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test @Config(qualifiers = "w390dp-h844dp-xxhdpi", fontScale = 1f)
    fun normalLight() = walk(1f, "-light")

    @Test @Config(qualifiers = "w390dp-h844dp-night-xxhdpi", fontScale = 1f)
    fun normalDark() = walk(1f, "-dark")

    @Test @Config(qualifiers = "w320dp-h640dp-xxhdpi", fontScale = 2f)
    fun lightWalk() = walk(2f, "")

    @Test @Config(qualifiers = "w320dp-h568dp-xxhdpi", fontScale = 2f)
    fun smallPhoneWalk() = walk(2f, "-small")

    @Test @Config(qualifiers = "w320dp-h640dp-night-xxhdpi", fontScale = 2f)
    fun darkWalk() = walk(2f, "-dark")

    private fun walk(scale: Float, suffix: String) = withWitnessWalk(rule, scale) { walk ->
        val prefix = if (scale == 2f) "rw-linear" else "rw-normal"
        walk.everyScreen { name, window ->
            val picture = "$prefix-$name$suffix"
            walk.measure(name, window, scale, picture)
        }
        walk.finish(strict = scale == 2f)
    }
}

internal typealias WitnessRule = AndroidComposeTestRule<ActivityScenarioRule<ComponentActivity>, ComponentActivity>

internal fun withWitnessWalk(
    rule: WitnessRule,
    scale: Float,
    downloading: Boolean? = null,
    body: (WitnessWalk) -> Unit,
) {
    TestShared.install()
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    if (scale == 2f) LinearFont.on(scale)
    try {
        body(WitnessWalk(rule, scope, downloading))
    } finally {
        scope.cancel()
        if (scale == 2f) LinearFont.off()
    }
}

internal fun witnessInsets(rule: WitnessRule, statusDp: Int = 0, navigationDp: Int = 0, keyboardPx: Int = 0) {
    val density = rule.density.density
    rule.runOnUiThread {
        val insets = WindowInsetsCompat.Builder()
            .setInsets(WindowInsetsCompat.Type.statusBars(), Insets.of(0, (statusDp * density).toInt(), 0, 0))
            .setVisible(WindowInsetsCompat.Type.statusBars(), statusDp > 0)
            .setInsets(WindowInsetsCompat.Type.navigationBars(), Insets.of(0, 0, 0, (navigationDp * density).toInt()))
            .setVisible(WindowInsetsCompat.Type.navigationBars(), navigationDp > 0)
            .setInsets(WindowInsetsCompat.Type.ime(), Insets.of(0, 0, 0, keyboardPx))
            .setVisible(WindowInsetsCompat.Type.ime(), keyboardPx > 0)
            .build()
        ViewCompat.dispatchApplyWindowInsets(rule.activity.findViewById<ViewGroup>(android.R.id.content), insets)
    }
    rule.waitForIdle()
}

internal fun witnessKeyboard(rule: WitnessRule, statusDp: Int): Float {
    val height = rule.onAllNodes(isRoot()).onFirst().fetchSemanticsNode().size.height
    val keyboard = (height * 0.42f).toInt()
    witnessInsets(rule, statusDp = statusDp, keyboardPx = keyboard)
    return (height - keyboard).toFloat()
}

@OptIn(ExperimentalMaterial3Api::class)
internal class WitnessWalk(
    private val rule: WitnessRule,
    private val scope: CoroutineScope,
    private val downloading: Boolean?,
) {
    private data class Route(val name: String, val core: Core, val screen: Screen)
    private data class Fields(val count: Int, val main: SemanticsMatcher?)
    private val route = mutableStateOf<Route?>(null)
    private val findings = linkedSetOf<String>()
    private var opened = 0

    init {
        rule.runOnUiThread { WindowCompat.setDecorFitsSystemWindows(rule.activity.window, false) }
        rule.setContent {
            route.value?.let { screen ->
                key(screen.name) {
                    CompositionLocalProvider(LocalRippleConfiguration provides null) {
                        ReturnWitnessApp(screen.core, screen.screen)
                    }
                }
            }
        }
    }

    fun everyScreen(check: (String, SemanticsMatcher?) -> Unit) = screens(false, check) { _, _, _ -> }

    fun fieldScreens(check: (String, Int, SemanticsMatcher?) -> Unit) = screens(true, { _, _ -> }, check)

    private fun world(
        online: Boolean = true,
        signedIn: Boolean = true,
        status: DeviceStatus = if (downloading == true) DeviceStatus.DOWNLOADING else DeviceStatus.UNAVAILABLE,
    ): DebugWorld {
        val available = status == DeviceStatus.AVAILABLE
        val world = DebugWorld(scope, device = FakeDeviceControl(status),
            world = FakeWorld(online = online, deviceAvailable = available), online = online, signedIn = signedIn,
            answers = listOf(
                FakeAnswer(F2, text = """{"marks":[{"part_label":"","text":"Small scratch","kind":"scratch"}]}"""),
                FakeAnswer(F5, text = """{"body":"Return recorded for {{SHOP}} on {{DATE}}."}"""),
                FakeAnswer(MODEL_TEST, text = "The model is ready to read a short note."),
            ))
        runBlocking {
            world.core.start()
            world.core.gate.refresh()
        }
        return world
    }

    private fun screens(
        keyboard: Boolean,
        check: (String, SemanticsMatcher?) -> Unit,
        checkFields: (String, Int, SemanticsMatcher?) -> Unit,
    ) {
        val core = world().core
        fun visit(
            name: String,
            screen: Screen,
            shown: SemanticsMatcher,
            fields: Fields? = null,
            dialog: Boolean = false,
            on: Core = core,
            prepare: () -> Unit = {},
        ) {
            if (keyboard && fields == null) return
            attempt(name, "screen") {
                rule.runOnIdle {
                    on.navHolder = null
                    route.value = Route(name, on, screen)
                }
                rule.waitForIdle()
                if (downloading != null) {
                    witnessInsets(rule, statusDp = if (!keyboard || downloading) 24 else 0,
                        navigationDp = if (keyboard) 0 else 48)
                    val expected = if (downloading && screen !in listOf(Screen.Tour, Screen.Setup)) 1 else 0
                    attempt(name, "model-bar") {
                        rule.onAllNodesWithTag("model-bar", useUnmergedTree = true).assertCountEquals(expected)
                    }
                }
                prepare()
                waitFor(shown)
                val window = if (dialog) {
                    val id = ancestors(rule.onNode(isDialog()).fetchSemanticsNode()).last().id
                    SemanticsMatcher("dialog window") { it.id == id }
                } else null
                opened++
                if (keyboard && fields != null) checkFields(name, fields.count, fields.main)
                else check(name, window)
            }
        }

        // Read the same part list as the full return walk.
        val kitFixture = TestShared.fixture("returns/r01.json").getValue("kit").jsonObject
        val parts = kitFixture.getValue("parts").jsonArray.take(3).mapIndexed { index, row ->
            Part(core.newId(), row.jsonObject.getValue("label").jsonPrimitive.content,
                if (index == 1) 2 else 1, "CAM-${index + 1}", listOf(View.FRONT))
        }

        for (step in 1..3) {
            visit("tour-$step", Screen.Tour, hasContentDescription(S("tour.card", "n" to step, "total" to 3))) {
                repeat(step - 1) { press("common.next") }
            }
        }
        visit("setup", Screen.Setup, field("shop_setup.shop_name"), fields(1, "setup.start"))
        visit("setup-filled", Screen.Setup, button("setup.start") and isEnabled()) {
            fill("shop_setup.shop_name", "Pine Camera")
        }
        Seed.workspace(core, "Pine Camera")
        visit("home-empty", Screen.Main(), words("home.empty"))
        visit("kits-empty", Screen.Kits, words("kits.empty"))
        visit("new-rental-no-kits", Screen.NewRental, button("kits.new"))
        visit("history-empty", Screen.History, words("history.empty"))
        visit("kit-new", Screen.KitEditor(), field("kit.name"), fields(4, "kit.save"))
        visit("kit-new-with-parts", Screen.KitEditor(), field("kit.name"), fields(7, "kit.save")) {
            press("kit.add_part")
            rule.onAllNodes(field("kit.part_label")).assertCountEquals(2)
        }
        val kit = checkNotNull(core.saveKit(null, "Camera field kit", parts))
        val other = checkNotNull(core.saveKit(null, "Lighting kit", parts.take(1)))
        visit("kits", Screen.Kits, hasText(kit.name))
        visit("kit-existing", Screen.KitEditor(kit.id), hasText(parts.first().label), fields(10, "kit.save"))
        visit("new-rental", Screen.NewRental, field("rental.due_at"), fields(1, "rental.open"))
        visit("new-rental-kit-choice", Screen.NewRental, hasText(other.name) and isSelected()) {
            tap(rule.onNode(hasText(other.name) and hasClickAction()))
        }
        visit("new-rental-invalid-date", Screen.NewRental, words("common.real_date")) {
            fill("rental.due_at", "tomorrow")
            press("rental.open")
        }

        val later = LocalDate.parse(core.today()).plusDays(2).toString()
        val out = checkNotNull(core.openRental(kit.id, later)).id
        visit("home-one-open", Screen.Main(), hasText(kit.name))
        visit("rental-desk-out", Screen.RentalDesk(out), words("capture.out_title"))
        visit("kit-in-use", Screen.KitEditor(kit.id), words("kit.in_use"))
        val back = checkNotNull(core.openRental(other.id, core.today())).id
        val returned = checkNotNull(core.openRental(kit.id, core.today())).id
        visit("home-more-than-one", Screen.Main(), hasText(other.name))
        visit("capture-out", Screen.Capture(out, Phase.OUT), words("capture.out_title"))
        visit("capture-out-type", Screen.Capture(out, Phase.OUT), field("capture.note"), fields(4, "capture.confirm")) {
            press("capture.type")
        }
        visit("capture-out-skip", Screen.Capture(out, Phase.OUT), field("capture.skip_reason"), fields(1, "capture.confirm")) {
            press("capture.skip")
        }
        visit("sign-off-out", Screen.SignOff(out, Phase.OUT), words("sign.out"))
        visit("sign-off-out-drawn", Screen.SignOff(out, Phase.OUT), button("sign.done")) { draw(0) }
        visit("sign-off-out-renter-drawn", Screen.SignOff(out, Phase.OUT), button("sign.done")) { draw(1) }
        visit("sign-off-out-one-signed", Screen.SignOff(out, Phase.OUT), words("sign.one_signed")) {
            saveDrawing(0)
        }
        visit("sign-off-out-both-signed", Screen.SignOff(out, Phase.OUT), words("sign.both_signed")) {
            if (core.rental(out)?.signed?.out_staff == null) saveDrawing(0)
            // The staff picture loads off the test's clock and moves the rows when it lands: wait for it, then tap.
            waitFor(hasContentDescription(S("sign.staff")))
            saveDrawing(1)
        }

        check(core.beginReturn(back))
        visit("capture-back", Screen.Capture(back, Phase.BACK), words("capture.back_title"))
        visit("capture-back-type", Screen.Capture(back, Phase.BACK), field("capture.note"), fields(4, "capture.confirm")) {
            press("capture.type")
        }
        visit("capture-back-skip", Screen.Capture(back, Phase.BACK), field("capture.skip_reason"), fields(1, "capture.confirm")) {
            press("capture.skip")
        }
        if (!keyboard && downloading == null) attempt("capture-mark-part-choice", "screen") {
            val ready = world(status = DeviceStatus.AVAILABLE).core
            Seed.workspace(ready)
            val readyKit = checkNotNull(ready.saveKit(null, kit.name, parts))
            val readyRental = checkNotNull(ready.openRental(readyKit.id, ready.today())).id
            visit("capture-mark-part-choice", Screen.Capture(readyRental, Phase.OUT), words("reason.needs_pick"), on = ready) {
                press("capture.type")
                fill("capture.note", "Small scratch")
                press("up.feature_f2_note_marks")
            }
        }
        visit("pair-board-empty", Screen.Pairs(back), words("pair.no_pair"))
        visit("marks-empty", Screen.Marks(back), words("marks.empty"))

        seedReturn(core, returned, parts)
        visit("rental-desk-back", Screen.RentalDesk(returned), words("pair.title"))
        visit("capture-back-saved-photo", Screen.Capture(returned, Phase.BACK), field("capture.note")) {
            waitFor(hasContentDescription(S("capture.out_picture")))
        }
        visit("pair-board", Screen.Pairs(returned), hasText(parts.first().label))
        visit("pair-zoom", Screen.Pairs(returned), isDialog(), dialog = true) { press("pair.zoom") }
        visit("missing-parts", Screen.Missing(returned), words("missing.mark_found_late"))
        visit("missing-parts-note", Screen.Missing(returned), field("missing.found_note"), fields(1, "missing.found_late")) {
            press("missing.mark_found_late")
        }
        visit("marks-review", Screen.Marks(returned), field("marks.note"), fields(1, "sign.back"))
        visit("marks-reviewed", Screen.Marks(returned), hasText("Checked under a lamp")) {
            fill("marks.note", "Checked under a lamp")
            press("mark.status.new")
            val mark = core.rentalMarks(returned).single()
            check(mark.status == MarkStatus.new)
        }
        visit("sign-off-back", Screen.SignOff(returned, Phase.BACK), words("sign.back"))
        visit("sign-off-back-drawn", Screen.SignOff(returned, Phase.BACK), button("sign.done")) { draw(0) }
        visit("sign-off-back-renter-drawn", Screen.SignOff(returned, Phase.BACK), button("sign.done")) { draw(1) }
        visit("sign-off-back-one-signed", Screen.SignOff(back, Phase.BACK), words("sign.one_signed")) {
            saveDrawing(0)
        }
        visit("sign-off-back-both-signed", Screen.SignOff(back, Phase.BACK), words("sign.both_signed")) {
            if (core.rental(back)?.signed?.back_staff == null) saveDrawing(0)
            // The staff picture loads off the test's clock and moves the rows when it lands: wait for it, then tap.
            waitFor(hasContentDescription(S("sign.staff")))
            saveDrawing(1)
        }
        visit("packet", Screen.Packet(returned), words("packet.preview"), fields(1, "rental.close"))
        visit("packet-close-rejected", Screen.Packet(returned), words("reason.signatures_or_reason_required")) {
            press("rental.close")
        }
        val more = Screen.Main(MainTab.More)
        visit("more", more, hasTestTag("more-screen"))
        visit("more-cloud-continue", more, hasTestTag("more-cloud-continue")) { core.setCloudHelp(true) }
        visit("cloud-questions", Screen.WhatGoesUpScreen(ask = true), hasTestTag("up-questions"))
        visit("cloud-questions-answered", Screen.WhatGoesUpScreen(ask = true), hasTestTag("country-JM") and hasClickAction()) {
            press("common.yes")
            tapTag("country-JM")
        }
        core.setSync(false)
        visit("more-sync-confirm", more, hasTestTag("more-sync-yes")) { tapTag("more-sync") }
        visit("more-workspace", more, field("setup.name"), fields(1, "common.save")) { tapTag("more-workspace") }
        visit("more-account", more, hasTestTag("more-account-kind")) { tapTag("more-account") }
        if (!keyboard) attempt("more-account-signed-out", "screen") {
            val signedOut = world(online = false, signedIn = false).core
            Seed.workspace(signedOut)
            visit("more-account-signed-out", more, hasTestTag("more-link-google"), on = signedOut) {
                tapTag("more-account")
            }
        }
        visit("more-sign-out-confirm", more, hasTestTag("more-sign-out-yes")) {
            tapTag("more-account")
            tapTag("more-sign-out")
        }
        visit("more-account-choice", more, hasTestTag("more-collision")) {
            core.link.value = LinkView.Clash("walk", OtherWorkspace(2, core.now(), "Account workspace"))
            tapTag("more-account")
        }
        core.link.value = null
        visit("more-copy", more, hasTestTag("more-copy-make")) { tapTag("more-copy") }
        visit("more-restore", more, hasTestTag("more-restore-pick")) { tapTag("more-restore") }
        visit("more-older-empty", more, words("more.copy_none")) { tapTag("more-older") }
        visit("more-bad-copy", more, hasTestTag("more-restore-error")) {
            tapTag("more-restore")
            chooseCopy("Invalid saved copy".encodeToByteArray(), hasTestTag("more-restore-error")) {
                tapTag("more-restore-pick")
            }
        }
        visit("more-restore-choice", more, hasTestTag("more-restore-ready")) {
            tapTag("more-restore")
            chooseCopy(core.copyArchive(), hasTestTag("more-restore-ready")) { tapTag("more-restore-pick") }
        }
        visit("more-older-choice", more, hasTestTag("more-older-open")) {
            if (core.olderWorkspaces().isEmpty()) check(core.archiveCurrent())
            val older = core.olderWorkspaces().first()
            tapTag("more-older")
            tapTag("more-older-${older.key}")
        }
        visit("more-delete", more, words("delete.step1")) { tapTag("more-delete") }
        visit("more-delete-confirm", more, hasTestTag("more-delete-type"), Fields(1, hasTestTag("more-delete-go"))) {
            tapTag("more-delete")
            tapTag("more-delete-next")
        }
        visit("model", Screen.GateScreen, hasTestTag("gate-words"))
        if (!keyboard && downloading != true) {
            visit("model-check-again", Screen.GateScreen, hasTestTag("gate-still-none")) { press("gate.check") }
        }
        if (!keyboard && downloading == null) attempt("model-ready", "screen") {
            val ready = world(status = DeviceStatus.AVAILABLE).core
            Seed.workspace(ready)
            visit("model-ready", Screen.GateScreen, hasTestTag("gate-try"), on = ready)
            visit("model-test-answer", Screen.GateScreen, hasTestTag("try-answer"), on = ready) { tapTag("gate-try") }
            val available = world(status = DeviceStatus.DOWNLOADABLE).core
            Seed.workspace(available)
            visit("model-can-download", Screen.GateScreen, button("gate.get"), on = available)
        }
        visit("about", Screen.AboutScreen, words("about.title"))
        visit("packet-copy-confirm", Screen.Packet(returned), isDialog(), dialog = true) {
            chooseCopy(core.copyArchive(), isDialog()) { press("packet.open_copy") }
        }
        visit("packet-save-pdf-picker", Screen.Packet(returned), words("packet.preview")) {
            press("packet.pdf")
            cancelPicker(Intent.ACTION_CREATE_DOCUMENT)
        }
        visit("packet-save-copy-picker", Screen.Packet(returned), words("packet.preview")) {
            press("packet.save_copy")
            cancelPicker(Intent.ACTION_CREATE_DOCUMENT)
        }

        if (!keyboard) {
            val offline = world(online = false).core
            Seed.workspace(offline)
            visit("ledger-empty", Screen.LedgerScreen, words("ledger.none"), on = offline)
            runBlocking {
                offline.env.jobStore.put(CloudJob("walk-waiting", F4, JobStatus.WAITING))
                offline.env.jobStore.put(CloudJob("walk-failed", F2, JobStatus.FAILED, uncertain = true))
            }
            visit("ledger-jobs", Screen.LedgerScreen, hasTestTag("job-failed"), on = offline) {
                waitFor(hasTestTag("job-waiting"))
            }

            core.answerEligibility(true, "JM")
            core.setCloudHelp(true)
            val text = Payload(F2, "Small scratch near the grip")
            core.whatGoesUp.recordSent(text)
            visit("what-goes-up-model", Screen.WhatGoesUpScreen(), hasTestTag("up-sent"))
            visit("what-goes-up-sync", Screen.WhatGoesUpScreen(), words("up.sync_line")) { press("up.tab_sync") }
            val textAnswer = CompletableDeferred<Decision>()
            try {
                visit("send-text", Screen.Capture(out, Phase.OUT), hasTestTag("up-payload")) {
                    core.sheetFlow.value = Core.SheetRequest(text, textAnswer)
                }
            } finally {
                core.sheetFlow.value = null
                textAnswer.cancel()
            }
            val photoAnswer = CompletableDeferred<Decision>()
            try {
                visit("send-photo", Screen.Capture(out, Phase.OUT), hasTestTag("up-tick")) {
                    core.sheetFlow.value = Core.SheetRequest(
                        Payload(F1, "Picture of camera body", listOf(Attachment("image", 24_000, "Camera body"))),
                        photoAnswer,
                    )
                }
                visit("send-photo-approved", Screen.Capture(out, Phase.OUT), hasTestTag("up-send") and isEnabled()) {
                    tapTag("up-tick")
                }
            } finally {
                core.sheetFlow.value = null
                photoAnswer.cancel()
            }
            try {
                visit("packet-send", Screen.Packet(returned), hasTestTag("up-payload")) { press("packet.in_cloud") }
            } finally {
                core.sheetFlow.value?.answer?.complete(Decision.NOT_NOW)
                rule.waitForIdle()
            }
            visit("packet-summary-draft", Screen.Packet(returned), hasText("Return recorded", substring = true)) {
                press("packet.in_cloud")
                waitFor(hasTestTag("up-send"))
                tapTag("up-send")
            }
            // A photo coming back from the camera is not walked: on Windows the test cannot make the camera's file link
            // (FileProvider finds no root for a backslash path), so the screen only shows "picture refused" here.
        }

        attempt("packet-close", "rental") { check(core.closeRental(returned, "Renter declined to sign").ok) }
        visit("rental-desk-closed", Screen.RentalDesk(returned), button("packet.title"))
        visit("packet-closed", Screen.Packet(returned), hasText(S("packet.close_reason"), substring = true))
        visit("history", Screen.History, field("history.search"), Fields(1, hasText(kit.name) and hasClickAction()))
        visit("history-by-tag", Screen.History, words("history.marks")) { fill("history.search", "CAM-1") }
        visit("history-no-match", Screen.History, words("history.no_matches")) { fill("history.search", "OTHER") }

        if (!keyboard) attempt("conflict-sheet", "screen") {
            val conflict = world().coreWithConflict()
            visit("conflict-sheet", Screen.Main(), hasTestTag("conflict-sheet"), on = conflict)
        }
    }

    private fun DebugWorld.coreWithConflict(): Core {
        runBlocking {
            Seed.workspace(core)
            core.syncNow()
            val (path, row) = account.written.entries.single()
            account.written[path] = JsonObject(row + mapOf(
                "name" to JsonPrimitive("Account workspace"), "revision" to JsonPrimitive(2),
            ))
            check(core.renameWorkspace("Edited workspace"))
            core.syncNow()
        }
        return core
    }

    private fun seedReturn(core: Core, id: String, parts: List<Part>) {
        val photo = checkNotNull(core.saveEvidence(photoBytes()))
        for ((index, part) in parts.withIndex()) {
            checkNotNull(core.confirm(id, Phase.OUT, part.part_id, View.FRONT,
                ConfirmedObservation("", "", true, part.qty), photo = if (index == 0) photo else null))
        }
        check(core.beginReturn(id))
        for ((index, part) in parts.withIndex()) {
            val note = if (index == 0) "Small scratch near the grip" else ""
            val count = if (index == 1) 0 else part.qty
            checkNotNull(core.confirm(id, Phase.BACK, part.part_id, View.FRONT,
                ConfirmedObservation("", note, count > 0, count),
                marks = if (note.isEmpty()) emptyList() else listOf(ProposedMark(note, MarkKind.SCRATCH)),
                photo = if (index == 0) photo else null))
        }
    }

    private fun photoBytes(): ByteArray {
        val picture = Bitmap.createBitmap(160, 100, Bitmap.Config.ARGB_8888)
        return try {
            picture.eraseColor(Color.DKGRAY)
            ByteArrayOutputStream().use { bytes ->
                check(picture.compress(Bitmap.CompressFormat.JPEG, 90, bytes))
                bytes.toByteArray()
            }
        } finally {
            picture.recycle()
        }
    }

    private fun chooseCopy(bytes: ByteArray, shown: SemanticsMatcher, launch: () -> Unit) {
        val file = File.createTempFile("rw-walk-", ".json", rule.activity.cacheDir)
        try {
            file.writeBytes(bytes)
            launch()
            deliverResult(Intent.ACTION_OPEN_DOCUMENT, Intent().setData(Uri.fromFile(file)))
            waitFor(shown)
        } finally {
            file.delete()
        }
    }

    private fun cancelPicker(action: String) = deliverResult(action, null, Activity.RESULT_CANCELED)

    private fun deliverResult(
        expectedAction: String,
        result: Intent?,
        resultCode: Int = Activity.RESULT_OK,
        beforeResult: (Intent) -> Unit = {},
    ) {
        rule.runOnIdle {
            val activity = shadowOf(rule.activity)
            val request = checkNotNull(activity.nextStartedActivityForResult).intent
            check(request.action == expectedAction) { "expected $expectedAction, opened ${request.action}" }
            beforeResult(request)
            activity.receiveResult(request, resultCode, result)
        }
        rule.waitForIdle()
    }

    private fun draw(index: Int) {
        tap(rule.onAllNodes(button("sign.draw"))[index])
        rule.onNodeWithContentDescription(S("sign.draw")).performScrollTo().performTouchInput {
            swipe(centerLeft + center / 2f, centerRight - center / 4f)
        }
        rule.onNode(button("sign.done")).assertIsEnabled()
    }

    private fun saveDrawing(index: Int) {
        draw(index)
        press("sign.done")
        waitFor(hasContentDescription(S(if (index == 0) "sign.staff" else "sign.renter")))
    }

    private fun words(key: String) = hasText(S(key))
    private fun button(key: String) = words(key) and hasClickAction()
    private fun field(key: String) = hasSetTextAction() and hasContentDescription(S(key))
    private fun fields(count: Int, main: String) = Fields(count, button(main))

    private fun waitFor(matcher: SemanticsMatcher) {
        rule.waitUntil(matcher.description, 5_000) {
            rule.onAllNodes(matcher).fetchSemanticsNodes().isNotEmpty() ||
                rule.onAllNodes(matcher, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
        }
    }

    private fun press(key: String) = tap(rule.onAllNodes(button(key) and isEnabled()).onFirst())
    private fun tapTag(tag: String) = tap(rule.onNodeWithTag(tag, useUnmergedTree = true))
    private fun fill(key: String, text: String) {
        val input = rule.onNode(field(key))
        tap(input)
        input.performTextReplacement(text)
        rule.waitForIdle()
    }

    fun tap(node: SemanticsNodeInteraction) {
        runCatching { node.performScrollTo() }
        node.performClick()
        rule.waitForIdle()
    }

    fun attempt(screen: String, node: String, action: () -> Unit) {
        try {
            action()
        } catch (failure: Exception) {
            report(screen, node, failure.message ?: failure.javaClass.simpleName)
        } catch (failure: AssertionError) {
            report(screen, node, failure.message ?: failure.javaClass.simpleName)
        } catch (failure: ComposeTimeoutException) {
            // A screen that never shows its words is a finding too; the walk goes on.
            report(screen, node, failure.message ?: failure.javaClass.simpleName)
        }
    }

    fun finish(strict: Boolean) {
        println("$opened screen states opened, ${findings.size} findings")
        findings.forEach(::println)
        // Words that cannot be read, and controls closer than 12 dp, fail at every size.
        val failing = if (strict) findings else findings.filter { "| contrast |" in it || " apart " in it }
        assertTrue(failing.joinToString("\n"), failing.isEmpty())
    }

    private fun windowNode(window: SemanticsMatcher?, unmerged: Boolean): SemanticsNodeInteraction =
        window?.let { rule.onNode(it, useUnmergedTree = unmerged) }
            ?: rule.onAllNodes(isRoot(), useUnmergedTree = unmerged).onFirst()

    fun root(window: SemanticsMatcher?, unmerged: Boolean = true): SemanticsNode =
        windowNode(window, unmerged).fetchSemanticsNode()

    private fun ancestors(node: SemanticsNode) = generateSequence(node) { it.parent }
    fun nodes(node: SemanticsNode): List<SemanticsNode> =
        listOf(node) + if (node.config.isClearingSemantics) emptyList() else node.children.flatMap(::nodes)

    private fun tag(node: SemanticsNode) = node.config.getOrNull(SemanticsProperties.TestTag)
    fun label(node: SemanticsNode): String =
        tag(node) ?: node.config.getOrNull(SemanticsProperties.Text)?.joinToString { it.text }
        ?: node.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString()
        ?: "node ${node.id}"

    private fun whole(node: SemanticsNode): Rect =
        Rect(node.positionInRoot, Size(node.size.width.toFloat(), node.size.height.toFloat()))

    fun overlaps(a: Rect, b: Rect, tolerance: Float): Boolean =
        minOf(a.right, b.right) - maxOf(a.left, b.left) > tolerance &&
            minOf(a.bottom, b.bottom) - maxOf(a.top, b.top) > tolerance

    fun report(screen: String, node: String, problem: String) {
        fun oneLine(text: String) = text.replace(Regex("\\s+"), " ").trim()
        findings += "$screen | ${oneLine(node)} | ${oneLine(problem)}"
    }

    private data class Exposure(val label: String, val height: Float, var shownTo: Float = 0f)

    fun measure(screen: String, window: SemanticsMatcher?, scale: Float, picture: String) {
        val density = rule.density.density
        val tolerance = density * 0.5f
        val exposure = mutableMapOf<Int, Exposure>()
        val start = root(window)
        val screenDp = rule.activity.resources.configuration.screenHeightDp
        val scrolls = nodes(start).filter { it.config.contains(SemanticsProperties.VerticalScrollAxisRange) }
        val handles = scrolls.associateWith { area ->
            rule.onNode(SemanticsMatcher("vertical scroll area") { it.id == area.id }, useUnmergedTree = true)
        }
        for ((area, handle) in handles) {
            val tall = area.boundsInRoot.height / density
            if (tall + 0.5f < screenDp / 4f) {
                report(screen, label(area), "only ${tall.toInt()} dp tall on a ${screenDp} dp screen")
            }
            attempt(screen, label(area)) {
                val range = checkNotNull(area.config.getOrNull(SemanticsProperties.VerticalScrollAxisRange))
                val initial = rule.runOnIdle { range.value() }
                if (initial > 0f) {
                    if (area.config.contains(SemanticsActions.ScrollToIndex)) {
                        handle.performSemanticsAction(SemanticsActions.ScrollToIndex) { it(0) }
                    } else {
                        handle.performSemanticsAction(SemanticsActions.ScrollBy) { it(0f, -initial) }
                    }
                    rule.waitForIdle()
                    if (rule.runOnIdle { range.value() } > 1f) {
                        report(screen, label(area), "could not reach the top of the screen")
                    }
                }
            }
        }

        attempt(screen, "picture at top") { savePicture(picture, window) }
        var samples = 0
        var textLayoutsSeen = 0
        fun sample() {
            val reported = findings.size
            val frame = root(window)
            val tree = nodes(frame)
            val reach = rule.onAllNodes(SemanticsMatcher("reachable node") { true })
                .fetchSemanticsNodes().mapTo(mutableSetOf()) { it.id }
            val merged = root(window, unmerged = false)
            val helper = rule.runOnIdle { checkLayout(frame, merged, reach, density) }
            helper.forEach { issue ->
                val split = issue.indexOf(": ")
                if (split > 0) report(screen, issue.take(split), issue.drop(split + 2))
                else report(screen, issue.substringBefore(" overlaps "), issue)
            }
            rule.runOnIdle {
                val pins = tree.filter {
                    tag(it) in setOf("model-bar", "bottom-action", "btn:back", "chip:signal", "chip:sync") ||
                        it.config.getOrNull(SemanticsProperties.Role) == Role.Tab
                }
                val controls = tree.filter { it.id in reach &&
                    (it.config.contains(SemanticsActions.OnClick) || it.config.contains(SemanticsActions.SetText)) }
                val controlIds = controls.mapTo(mutableSetOf()) { it.id }
                for (node in tree) {
                    val box = whole(node)
                    val seen = node.boundsInRoot
                    val chain = ancestors(node).toList()
                    val editable = node.config.contains(SemanticsActions.SetText)
                    val layouts = textLayouts(node)
                    textLayoutsSeen += layouts.size
                    if (layouts.any { !isLinear(it, scale) }) {
                        report(screen, label(node), "text scale is not ${(scale * 100).toInt()}%")
                    }
                    if ((node.id in controlIds || layouts.any { it.layoutInput.text.text.isNotBlank() }) &&
                        box.width > 0f && box.height > 0f
                    ) {
                        val covered = exposure.getOrPut(node.id) { Exposure(label(node), box.height) }
                        // Follow the visible part of the box from top to bottom as the screen scrolls.
                        if (seen.height > 0f && seen.left <= box.left + tolerance && seen.right >= box.right - tolerance) {
                            val hidden = pins.filter { bar -> chain.none { it.id == bar.id } }
                                .map { it.boundsInRoot }.filter { overlaps(it, seen, tolerance) }.sortedBy { it.top }
                            var top = maxOf(seen.top, box.top)
                            fun addVisibleUntil(bottom: Float) {
                                if (top - box.top <= covered.shownTo + tolerance) {
                                    covered.shownTo = maxOf(covered.shownTo, minOf(bottom, box.bottom) - box.top)
                                }
                            }
                            for (bar in hidden) {
                                addVisibleUntil(bar.top)
                                top = maxOf(top, bar.bottom)
                            }
                            if (top < seen.bottom) addVisibleUntil(minOf(seen.bottom, box.bottom))
                        }
                    }
                    if (editable && node.id in controlIds) {
                        val name = label(node)
                        if (!node.config.contains(SemanticsActions.OnClick)) {
                            if (box.width < 48f * density - tolerance || box.height < 48f * density - tolerance) {
                                report(screen, name, "touch size ${(box.width / density).toInt()}x${(box.height / density).toInt()} dp")
                            }
                            if (box.left < frame.boundsInRoot.left + 16f * density - tolerance ||
                                box.right > frame.boundsInRoot.right - 16f * density + tolerance) {
                                report(screen, name, "less than 16 dp from a side edge")
                            }
                        }
                        for (other in controls) {
                            if (chain.any { it.id == other.id } || ancestors(other).any { it.id == node.id }) continue
                            if (other.config.contains(SemanticsActions.SetText) && other.id < node.id) continue
                            if (overlaps(seen, other.boundsInRoot, tolerance)) report(screen, name, "overlaps ${label(other)}")
                        }
                    }
                }
            }
            CaptureKit.contrastProblems(rule, windowNode(window, unmerged = true), ownView = window != null).forEach { report(screen, "contrast", it) }
            if (scale == 2f && findings.size > reported) attempt(screen, "picture at scroll step $samples") {
                savePicture("$picture-step-$samples", window)
            }
            samples++
        }
        val sampleHere = { attempt(screen, "layout at scroll step $samples") { sample() } }
        sampleHere()
        for ((area, handle) in handles) attempt(screen, label(area)) {
            val range = checkNotNull(area.config.getOrNull(SemanticsProperties.VerticalScrollAxisRange))
            var steps = 0
            while (true) {
                val (offset, end) = rule.runOnIdle { range.value() to range.maxValue() }
                if (offset >= end - 1f) break
                if (!area.config.contains(SemanticsActions.ScrollBy) || steps++ >= 200) {
                    report(screen, label(area), "could not reach the end of the screen")
                    break
                }
                val viewport = handle.fetchSemanticsNode().boundsInRoot.height
                handle.performSemanticsAction(SemanticsActions.ScrollBy) { it(0f, maxOf(1f, viewport / 2f)) }
                rule.waitForIdle()
                if (rule.runOnIdle { range.value() } <= offset) {
                    report(screen, label(area), "could not reach the end of the screen")
                    break
                }
                sampleHere()
            }
        }
        if (textLayoutsSeen == 0) report(screen, "text", "no measured text layout")
        val hidden = exposure.values.filter { it.shownTo < it.height - tolerance }
        hidden.forEach {
            report(screen, it.label, "part stays clipped or under a pinned bar after scrolling")
        }
        if (scale == 1f || hidden.isNotEmpty()) attempt(screen, "picture at end of scroll") {
            savePicture("$picture-end", window)
        }
    }
    private fun isLinear(layout: TextLayoutResult, scale: Float): Boolean {
        val density = layout.layoutInput.density
        return density.fontScale == scale && with(density) {
            listOf(12, 20, 36, 64).all {
                kotlin.math.abs(it.sp.toPx() - it * scale * this.density) < 0.5f
            }
        }
    }

    fun savePicture(name: String, window: SemanticsMatcher? = null) {
        val target = windowNode(window, unmerged = true)
        // A dialog is pictured from its own view: captureToImage gives the screen behind it.
        val picture = if (window != null) CaptureKit.drawn(rule, target.fetchSemanticsNode()) else target.captureToImage().asAndroidBitmap()
        File(CaptureKit.dir, "$name.png").apply { parentFile?.mkdirs() }.outputStream().use {
            check(picture.compress(Bitmap.CompressFormat.PNG, 100, it)) { "Could not save $name" }
        }
    }
}

private fun checkLayout(root: SemanticsNode, merged: SemanticsNode, reachable: Set<Int>, density: Float): List<String> {
    val out = mutableListOf<String>()
    val clickable = mutableListOf<SemanticsNode>()
    // Only measure controls a person can reach.
    fun walk(n: SemanticsNode) {
        if (n.config.contains(SemanticsActions.OnClick) && n.boundsInRoot.width > 0 && n.id in reachable) clickable += n
        if (!n.config.isClearingSemantics) n.children.forEach { walk(it) }
    }
    walk(root)
    fun dp(r: Rect) = Rect(r.left / density, r.top / density, r.right / density, r.bottom / density)
    fun name(n: SemanticsNode): String = n.config.getOrNull(SemanticsProperties.TestTag)
        ?: textOf(n) ?: n.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString() ?: "node ${n.id}"
    val screen = dp(root.boundsInRoot)
    // The whole control, even the part a scroll edge hides: a control half under the footer is still 48 tall.
    fun whole(n: SemanticsNode): Rect = dp(Rect(n.positionInRoot, androidx.compose.ui.geometry.Size(n.size.width.toFloat(), n.size.height.toFloat())))
    for (n in clickable) {
        val seen = dp(n.boundsInRoot)
        if (seen.width <= 0f || seen.height <= 0f) continue
        val b = whole(n)
        val label = name(n)
        if (b.height < 47.5f || b.width < 47.5f) out += "$label: touch size ${b.width.toInt()}x${b.height.toInt()} (needs 48)"
        if (!inSideScroll(n) && (b.left < screen.left + 15.5f || b.right > screen.right - 15.5f)) out += "$label: ${(b.left - screen.left).toInt()} / ${(screen.right - b.right).toInt()} from the edges (needs 16)"
        for (t in textNodes(n)) {
            val tb = whole(t)
            if (tb.width <= 0f || t.boundsInRoot.height <= 0f) continue
            // A text box can fill a row even when the words only use part of it.
            for (layout in textLayouts(t)) {
                val lines = (0 until layout.lineCount).filter { line ->
                    layout.getLineEnd(line, visibleEnd = true) > layout.getLineStart(line)
                }
                if (lines.isEmpty()) continue
                val left = tb.left + lines.minOf(layout::getLineLeft).coerceIn(0f, layout.size.width.toFloat()) / density
                val right = tb.left + lines.maxOf(layout::getLineRight).coerceIn(0f, layout.size.width.toFloat()) / density
                if (left - b.left < 7.5f || b.right - right < 7.5f) {
                    out += "$label: \"${layout.layoutInput.text}\" is ${(left - b.left).toInt()} / ${(b.right - right).toInt()} inside (needs 8)"
                }
            }
        }
    }
    val pairs = clickable.filter { dp(it.boundsInRoot).let { b -> b.bottom > screen.top && b.top < screen.bottom } }
    for (i in pairs.indices) for (j in i + 1 until pairs.size) {
        val a = pairs[i]; val c = pairs[j]
        if (isAncestor(a, c) || isAncestor(c, a)) continue
        val ra = dp(a.boundsInRoot); val rc = dp(c.boundsInRoot)
        val overlapX = minOf(ra.right, rc.right) - maxOf(ra.left, rc.left)
        val overlapY = minOf(ra.bottom, rc.bottom) - maxOf(ra.top, rc.top)
        if (overlapX > 0.5f && overlapY > 0.5f) out += "${name(a)} overlaps ${name(c)}"
        else if (overlapY > 0.5f && -overlapX < 11.5f) out += "${name(a)} and ${name(c)}: ${(-overlapX).toInt()} apart on one row (needs 12)"
        else if (overlapX > 0.5f && -overlapY < 11.5f) out += "${name(a)} and ${name(c)}: ${(-overlapY).toInt()} apart in one column (needs 12)"
    }
    // No raw date on screen: every date reads like "Tue 17 Nov".
    // The packet summary is the one exception: it shows the words that go into the packet, with the date as sent.
    fun allNodes(n: SemanticsNode): List<SemanticsNode> =
        listOf(n) + if (n.config.isClearingSemantics) emptyList() else n.children.flatMap { allNodes(it) }
    val tree = allNodes(root)
    for (t in tree.mapNotNull(::textOf)) if (!isPacketSummary(t) && Regex("""\b\d{4}-\d{2}-\d{2}""").containsMatchIn(t)) out += "raw date on screen: \"$t\""
    // Text is cut when the line limit hides it or a line ends in an ellipsis.
    for (n in tree) {
        for (r in textLayouts(n)) {
            val cut = r.multiParagraph.didExceedMaxLines || (0 until r.lineCount).any { r.isLineEllipsized(it) }
            if (cut) out += "cut text: \"${r.layoutInput.text}\""
            // A word broken in two across lines ("Trou / sers") is as bad as a cut one.
            val t = r.layoutInput.text.text
            for (line in 0 until r.lineCount - 1) {
                val end = r.getLineEnd(line)
                if (end !in 1 until t.length || !t[end - 1].isLetterOrDigit() || !t[end].isLetterOrDigit()) continue
                // An id of 14 or more characters (a model name, a job id) is not a word and may break anywhere.
                val word = Regex("""\S+""").findAll(t).first { end in it.range }.value
                if (word.length < 14) out += "word split across lines: \"$t\""
            }
        }
    }
    out += a11yProblems(merged, density)
    return out.distinct()
}

/**
 * Every control and text field has a name for the screen reader. Moving to the next control stays in reading order.
 */
private fun a11yProblems(root: SemanticsNode, density: Float): List<String> {
    val out = mutableListOf<String>()
    fun all(n: SemanticsNode): List<SemanticsNode> = listOf(n) + n.children.flatMap { all(it) }
    val controls = all(root).filter {
        (it.config.contains(SemanticsActions.OnClick) || it.config.contains(SemanticsActions.SetText)) &&
            it.boundsInRoot.width > 0f && it.boundsInRoot.height > 0f
    }
    fun said(n: SemanticsNode): String = (n.config.getOrNull(SemanticsProperties.ContentDescription).orEmpty() +
        n.config.getOrNull(SemanticsProperties.Text).orEmpty().map { it.text }).joinToString(" ").trim()
    fun where(n: SemanticsNode): String = n.config.getOrNull(SemanticsProperties.TestTag)
        ?: said(n).ifEmpty { "${n.config.getOrNull(SemanticsProperties.Role) ?: "control"} at ${(n.boundsInRoot.left / density).toInt()},${(n.boundsInRoot.top / density).toInt()} dp (${n.config.map { it.key.name }.joinToString()})" }
    for (n in controls) if (said(n).isEmpty()) out += "${where(n)}: no screen reader name"
    for (i in 1 until controls.size) {
        val a = controls[i - 1]; val b = controls[i]
        // Back up = the next control sits wholly above this one, not beside it on the same row.
        val up = (a.boundsInRoot.top - b.boundsInRoot.bottom) / density
        if (up > 0f) out += "focus goes back up: ${where(b)} after ${where(a)} (${(up + b.boundsInRoot.height / density).toInt()} dp up)"
    }
    return out
}

/** True inside a row that scrolls sideways, where a control may run past the edge on purpose. */
private fun inSideScroll(n: SemanticsNode): Boolean {
    var p = n.parent
    while (p != null) {
        if (p.config.contains(SemanticsProperties.HorizontalScrollAxisRange)) return true
        p = p.parent
    }
    return false
}

private fun textOf(n: SemanticsNode): String? = n.config.getOrNull(SemanticsProperties.Text)?.joinToString { it.text }
private fun textLayouts(n: SemanticsNode): List<TextLayoutResult> {
    val results = mutableListOf<TextLayoutResult>()
    n.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action?.invoke(results)
    return results
}

private fun textNodes(n: SemanticsNode): List<SemanticsNode> =
    n.children.flatMap { c -> (if (c.config.contains(SemanticsProperties.Text)) listOf(c) else emptyList()) + textNodes(c) }
private fun isAncestor(a: SemanticsNode, c: SemanticsNode): Boolean {
    var p = c.parent
    while (p != null) {
        if (p.id == a.id) return true
        p = p.parent
    }
    return false
}

private fun isPacketSummary(text: String) =
    text.startsWith("Return summary for ") || text.startsWith("Return recorded for ")
