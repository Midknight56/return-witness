package com.midknightltd.returnwitness.ui

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.text.TextLayoutResult
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.returnwitness.data.MODEL_TEST
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.debug.FakeDeviceControl
import com.midknightltd.returnwitness.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

// On the model screen's Try it, the time line read "To / ok / 0.0 / s" at 320 dp and 200% text (25 Nov 2026): a word
// broke inside. The line stays whole on one line, and moves under the chip when the row is too narrow for both.
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class TryTimeWholeTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() { TestShared.install(); LinearFont.on(2f) }
    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    private fun check(name: String) {
        val world = DebugWorld(
            scope,
            device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(feature = MODEL_TEST, text = "Circle")),
        )
        rule.setContent { ProvideAppPalette { ProvideHead { ScreensModel(world.core, onBack = {}) } } }
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("gate-try").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("gate-try").performScrollTo().performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("try-answer").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("try-answer").performScrollTo()
        CaptureKit.save(rule, "try-time/android-$name")
        val time = rule.onNode(hasText("Took", substring = true))
        time.performScrollTo()
        val node = time.fetchSemanticsNode()
        val text = node.config.getOrNull(SemanticsProperties.Text)!!.joinToString { it.text }
        assertTrue(text, Regex("""^Took[\s\u00A0]\d+\.\d[\s\u00A0]s$""").matches(text))
        val layouts = mutableListOf<TextLayoutResult>()
        node.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action?.invoke(layouts)
        assertEquals("$name: \"$text\" lines", 1, layouts.single().lineCount)
        val root = rule.onRoot().fetchSemanticsNode().boundsInRoot
        assertTrue("$name: the time line runs past the screen", node.boundsInRoot.right <= root.right + 0.5f)
    }

    @Config(qualifiers = "w320dp-h760dp-notnight", fontScale = 2f) @Test fun at320Light() = check("320-light")
    @Config(qualifiers = "w320dp-h760dp-night", fontScale = 2f) @Test fun at320Dark() = check("320-dark")
    @Config(qualifiers = "w390dp-h760dp-notnight", fontScale = 2f) @Test fun at390Light() = check("390-light")
    @Config(qualifiers = "w390dp-h760dp-night", fontScale = 2f) @Test fun at390Dark() = check("390-dark")
}
