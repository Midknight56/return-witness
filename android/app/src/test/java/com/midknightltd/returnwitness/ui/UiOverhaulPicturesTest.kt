package com.midknightltd.returnwitness.ui

import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalRippleConfiguration
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.performClick
import com.midknightltd.hybridkit.gate.DeviceStatus
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Pictures of the four screens of the 24 Nov 2026 redesign (Check out, Pair board, Missing parts, Return packet) at 390 and
 * at 320 dp with text at 200%, light and dark, for the board beside the app (tools/ui_receipts.mjs --app-dir). They are
 * pictures, not checks: nothing fails on how they look. The walk is the judge walk's. A press ripple never ends under
 * Robolectric, so a tab would show a grey patch: the ripple is off here.
 */
@OptIn(ExperimentalMaterial3Api::class)
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class UiOverhaulPicturesTest {
    @get:Rule val rule = createComposeRule()

    @Test @Config(qualifiers = "w390dp-h844dp-notnight-xxhdpi") fun row390Light() = shoot("390-light", 1f)
    @Test @Config(qualifiers = "w390dp-h844dp-night-xxhdpi") fun row390Dark() = shoot("390-dark", 1f)
    @Test @Config(qualifiers = "w320dp-h1500dp-notnight-xxhdpi") fun row320Light() = shoot("320-200-light", 2f)
    @Test @Config(qualifiers = "w320dp-h1500dp-night-xxhdpi") fun row320Dark() = shoot("320-200-dark", 2f)

    private fun shoot(row: String, fontScale: Float) {
        com.midknightltd.returnwitness.logic.TestShared.install()
        RuntimeEnvironment.setFontScale(fontScale)
        val walk = JudgeWalk(rule)
        try {
            with(walk) {
                start(online = true, device = DeviceStatus.AVAILABLE) { content ->
                    CompositionLocalProvider(LocalRippleConfiguration provides null) { content() }
                }
                createKit(parts)
                openRental()
                for (part in parts) {
                    see(part)
                    if (part == "Mount plate") picture("01-check-out", row)
                    press("capture.type")
                    press("capture.confirm")
                }
                sign(staff = true)
                sign(staff = false)
                press("common.done")
                press("capture.back_title")
                for (part in parts) {
                    see(part)
                    press("capture.type")
                    if (part == charger) press("capture.absent")
                    if (part == parts.first()) {
                        fill("capture.note", scratch)
                        press("up.feature_f2_note_marks")
                    }
                    press("capture.confirm")
                }
                see(S("pair.title"))
                // The board shows Camera body, the part with the note: step back to it.
                repeat(parts.size) { runCatching { rule.onNode(button("pair.previous")).performClick() } }
                picture("02-pair-board", row)
                press("missing.title")
                see(charger)
                picture("03-missing-parts", row)
                press("marks.title")
                press("sign.back")
                sign(staff = true)
                sign(staff = false)
                press("common.done")
                press("rental.close")
                see(S("packet.title"))
                picture("04-return-packet", row)
            }
        } finally {
            walk.stop()
        }
    }

    private fun JudgeWalk.picture(name: String, row: String) {
        rule.waitForIdle()
        CaptureKit.save(rule, "ui-overhaul/$name-$row")
    }
}
