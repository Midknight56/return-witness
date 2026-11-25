package com.midknightltd.returnwitness.ui

import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalRippleConfiguration
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.text.TextLayoutResult
import com.midknightltd.hybridkit.gate.DeviceStatus
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.test.assertEquals

// Two finds of the emulator walk (24 Nov 2026, Pixel size 411 dp, largest text). A kit of one part: the Missing parts
// tray keeps the board's slot size (a grid of 4), not one slot across the whole tray; and "Present 1" stays on one
// line in its chip (the Out and Back slots stack when the chip has no room side by side).
@OptIn(ExperimentalMaterial3Api::class)
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class EmulatorWalkFixesTest {
    @get:Rule val rule = createComposeRule()

    // The phone's own text size curve (as the emulator walk) and a straight 200% (every size doubled).
    @Test @Config(qualifiers = "w411dp-h914dp-xxhdpi") fun pixel411LargestText() = walk(2f, linear = false, tag = "pixel411LargestText")
    @Test @Config(qualifiers = "w411dp-h914dp-xxhdpi") fun pixel411Linear200() = walk(2f, linear = true, tag = "pixel411Linear200")
    @Test @Config(qualifiers = "w320dp-h1500dp-xxhdpi") fun small320Linear200() = walk(2f, linear = true, tag = "small320Linear200")
    @Test @Config(qualifiers = "w390dp-h844dp-xxhdpi") fun normalText() = walk(1f, linear = false, tag = "normalText")

    private fun walk(fontScale: Float, linear: Boolean, tag: String = "") {
        com.midknightltd.returnwitness.logic.TestShared.install()
        RuntimeEnvironment.setFontScale(fontScale)
        if (linear) LinearFont.on(fontScale)
        val walk = JudgeWalk(rule)
        try {
            with(walk) {
                start(online = true, device = DeviceStatus.AVAILABLE) { content ->
                    CompositionLocalProvider(LocalRippleConfiguration provides null) { content() }
                }
                createKit(listOf("Part"))
                openRental()
                see("Part")
                press("capture.type")
                press("capture.confirm")
                sign(staff = true)
                sign(staff = false)
                press("common.done")
                press("capture.back_title")
                see("Part")
                press("capture.type")
                press("capture.confirm")
                see(S("pair.title"))
                rule.waitForIdle()
                CaptureKit.save(rule, "emu-fixes/pair-board-$tag")
                val chips = rule.onAllNodesWithText("${S("capture.present")} 1", useUnmergedTree = true).fetchSemanticsNodes()
                assertEquals(2, chips.size, "Out and Back each show Present 1")
                chips.forEach { node ->
                    val out = mutableListOf<TextLayoutResult>()
                    node.config[SemanticsActions.GetTextLayoutResult].action?.invoke(out)
                    assertEquals(1, out.single().lineCount, "Present 1 broke over ${out.single().lineCount} lines")
                }
                press("missing.title")
                rule.waitForIdle()
                CaptureKit.save(rule, "emu-fixes/missing-parts-$tag")
                val d = rule.density.density
                val tray = rule.onNodeWithTag("tray").fetchSemanticsNode().boundsInRoot
                val slot = rule.onAllNodesWithTag("tray:slot").fetchSemanticsNodes().single().boundsInRoot
                val inner = Tokens.inner.value
                val want = ((tray.width / d) - 2 * inner - 3 * inner) / 4
                assertEquals(want, slot.width / d, 1f, "one part's slot is ${slot.width / d} dp wide; a slot of the 4 column tray is $want")
            }
        } finally {
            LinearFont.off()
            walk.stop()
        }
    }
}
