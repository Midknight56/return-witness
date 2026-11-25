package com.midknightltd.returnwitness.ui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.core.view.WindowCompat
import kotlin.math.abs
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w320dp-h568dp-xxhdpi", fontScale = 2f)
class ScrollRoomTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun thePhoneBarsReachTheLayout() {
        rule.runOnUiThread { WindowCompat.setDecorFitsSystemWindows(rule.activity.window, false) }
        rule.setContent {
            Box(Modifier.fillMaxSize().safeDrawingPadding()) {
                Box(Modifier.fillMaxSize().testTag("bar-probe"))
            }
        }
        witnessInsets(rule)
        val probe = rule.onNodeWithTag("bar-probe")
        val before = probe.fetchSemanticsNode().boundsInRoot
        witnessInsets(rule, statusDp = 24, navigationDp = 48)
        val after = probe.fetchSemanticsNode().boundsInRoot
        val density = rule.density.density
        assertTrue("status bar should use 24 dp", abs(after.top - before.top - 24 * density) <= 1f)
        assertTrue("navigation bar should use 48 dp", abs(before.bottom - after.bottom - 48 * density) <= 1f)
    }

    @Test fun plain() = checkRoom(downloading = false)
    @Test fun withModelDownload() = checkRoom(downloading = true)

    private fun checkRoom(downloading: Boolean) = withWitnessWalk(rule, 2f, downloading) { walk ->
        val areas = SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange)
        walk.everyScreen { name, window ->
            val root = walk.root(window)
            val density = rule.density.density
            val scrolls = walk.nodes(root).filter(areas::matches)
            if (scrolls.isEmpty()) walk.report(name, "scroll area", "no area that scrolls up and down")
            for (node in scrolls) {
                val height = node.boundsInRoot.height / density
                if (height + 0.5f < 568f / 4f) {
                    walk.report(name, walk.label(node), "${height.toInt()} dp tall on a 568 dp screen (needs 142 dp)")
                }
            }
            if (window == null) CaptureKit.scrollRoomProblems(rule, density).forEach {
                walk.report(name, "scroll area", it)
            }
        }
        walk.finish(strict = true)
    }
}
