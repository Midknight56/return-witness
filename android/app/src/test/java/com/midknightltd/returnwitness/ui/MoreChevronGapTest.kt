package com.midknightltd.returnwitness.ui

import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalRippleConfiguration
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.returnwitness.data.Core
import com.midknightltd.returnwitness.data.answerEligibility
import com.midknightltd.returnwitness.data.createShop
import com.midknightltd.returnwitness.data.latestKits
import com.midknightltd.returnwitness.data.openRental
import com.midknightltd.returnwitness.data.setCloudHelp
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.logic.TestShared
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.text.TextLayoutResult
import org.junit.Assert.assertTrue
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import androidx.compose.ui.test.onRoot

// On More at 320 dp with text at 200%, each row's name keeps 12 dp clear of its chevron (">"): before, the chevron touched
// "On device model".
@OptIn(ExperimentalMaterial3Api::class)
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class MoreChevronGapTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @After fun tearDown() = scope.cancel()

    @Test
    @Config(qualifiers = "w320dp-h1500dp-notnight-xxhdpi")
    fun rowNamesKeepTwelveDpFromTheirChevronAt200Percent() {
        TestShared.install()
        RuntimeEnvironment.setFontScale(2f)
        val core = DebugWorld(scope).core
        runBlocking { core.start() }
        check(core.createShop("Camera desk", "Camera kit", "Camera body"))
        rule.setContent {
            CompositionLocalProvider(LocalRippleConfiguration provides null) { ReturnWitnessApp(core) }
        }
        rule.onNodeWithText(S("tab.more")).performClick()
        rule.waitForIdle()
        val density = rule.onRoot().fetchSemanticsNode().layoutInfo.density.density
        val name = rule.onNodeWithText(S("more.model"), useUnmergedTree = true).fetchSemanticsNode()
        val out = mutableListOf<TextLayoutResult>()
        name.config[SemanticsActions.GetTextLayoutResult].action?.invoke(out)
        val layout = out.single()
        val textRight = name.positionInRoot.x + (0 until layout.lineCount).maxOf { layout.getLineRight(it) }
        val chevron = rule.onAllNodesWithText(">", useUnmergedTree = true).fetchSemanticsNodes()
            .minBy { kotlin.math.abs(it.boundsInRoot.center.y - name.boundsInRoot.center.y) }
        val arrow = mutableListOf<TextLayoutResult>()
        chevron.config[SemanticsActions.GetTextLayoutResult].action?.invoke(arrow)
        val arrowLeft = chevron.positionInRoot.x + arrow.single().getLineLeft(0)
        val gap = (arrowLeft - textRight) / density
        assertTrue("On device model ends $gap dp from its chevron (needs 12)", gap >= 11.5f)
    }
}
