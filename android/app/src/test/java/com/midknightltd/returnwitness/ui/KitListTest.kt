package com.midknightltd.returnwitness.ui

import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalRippleConfiguration
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performClick
import com.midknightltd.hybridkit.gate.DeviceStatus
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

// The Kits list showed "1 record" or "3 records" under each kit: the number was the kit's parts, called records. The
// web list shows the kit's name only, and so does this one.
@OptIn(ExperimentalMaterial3Api::class)
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class KitListTest {
    @get:Rule val rule = createComposeRule()

    @Test @Config(qualifiers = "w411dp-h914dp-xxhdpi") fun normalText() = list(1f, "normalText")
    @Test @Config(qualifiers = "w411dp-h914dp-xxhdpi") fun largestText() = list(2f, "largestText")

    private fun list(fontScale: Float, tag: String) {
        com.midknightltd.returnwitness.logic.TestShared.install()
        RuntimeEnvironment.setFontScale(fontScale)
        val walk = JudgeWalk(rule)
        try {
            with(walk) {
                start(online = true, device = DeviceStatus.AVAILABLE) { content ->
                    CompositionLocalProvider(LocalRippleConfiguration provides null) { content() }
                }
                createKit(listOf("Camera body", "Lens", "Charger"))
                press("kits.title")
                see(S("kits.new"))
                rule.waitForIdle()
                CaptureKit.save(rule, "kit-list/kits-$tag")
                rule.onAllNodesWithText("record", substring = true, ignoreCase = true, useUnmergedTree = true).assertCountEquals(0)
                // A row still opens its kit.
                rule.onAllNodes(hasText(S("shop_setup.starter_kit"), ignoreCase = true) and hasClickAction())[0].performClick()
                see(S("kit.edit_title"))
            }
        } finally {
            walk.stop()
        }
    }
}
