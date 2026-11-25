package com.midknightltd.returnwitness.ui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.dp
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
class KeyboardRoomTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun theTestKeyboardReachesTheLayout() {
        rule.runOnUiThread { WindowCompat.setDecorFitsSystemWindows(rule.activity.window, false) }
        rule.setContent {
            Box(Modifier.fillMaxSize().imePadding()) {
                Box(Modifier.align(Alignment.BottomCenter).size(10.dp).testTag("probe"))
            }
        }
        val probe = rule.onNodeWithTag("probe")
        val before = probe.fetchSemanticsNode().boundsInRoot.bottom
        val top = witnessKeyboard(rule, statusDp = 0)
        val after = probe.fetchSemanticsNode().boundsInRoot.bottom
        assertTrue("probe started at $before and moved to $after with keyboard top $top",
            before > top + 1f && abs(after - top) <= 1f)
    }

    @Test fun plain() = checkRoom(downloading = false)
    @Test fun withStatusAndModelDownload() = checkRoom(downloading = true)

    private fun checkRoom(downloading: Boolean) = withWitnessWalk(rule, 2f, downloading) { walk ->
        val status = if (downloading) 24 else 0
        walk.fieldScreens { name, fields, main ->
            val selectors = rule.onAllNodes(hasSetTextAction()).fetchSemanticsNodes()
            if (selectors.size != fields) {
                walk.report(name, "fields", "found ${selectors.size}, expected $fields")
            }
            selectors.forEachIndexed { index, node ->
                val label = walk.label(node)
                walk.attempt(name, label) {
                    val input = rule.onNode(SemanticsMatcher("field $index") { it.id == node.id })
                    witnessInsets(rule, statusDp = status)
                    walk.attempt(name, label) {
                        walk.tap(input)
                        input.assertIsFocused()
                    }
                    val top = witnessKeyboard(rule, status)
                    try {
                        walk.attempt(name, label) {
                            revealAboveKeyboard(input, top)
                            val field = input.fetchSemanticsNode()
                            val actual = field.config.getOrNull(SemanticsProperties.Focused)
                            if (actual != true || !isWholeAboveKeyboard(field, top, status)) {
                                val seen = field.boundsInRoot
                                walk.report(name, label, "focused field shows ${seen.height.toInt()} of ${field.size.height} px, bottom ${seen.bottom.toInt()}, keyboard top ${top.toInt()}")
                            }
                        }
                        if (main != null) walk.attempt(name, "main button") {
                            val button = rule.onAllNodes(main).onLast()
                            revealAboveKeyboard(button, top)
                            val action = button.fetchSemanticsNode()
                            val box = action.boundsInRoot
                            if (!isWholeAboveKeyboard(action, top, status) ||
                                box.height / rule.density.density < 44f
                            ) {
                                walk.report(name, walk.label(action), "main button cannot be shown whole above the keyboard")
                            }
                            val fieldNow = input.fetchSemanticsNode().boundsInRoot
                            if (walk.overlaps(fieldNow, box, 1f)) {
                                walk.report(name, label, "main button covers the field")
                            }
                        }
                    } finally {
                        witnessInsets(rule, statusDp = status)
                    }
                }
            }
        }
        walk.finish(strict = true)
    }

    private fun isWholeAboveKeyboard(
        node: androidx.compose.ui.semantics.SemanticsNode,
        keyboardTop: Float,
        statusDp: Int,
    ): Boolean {
        val seen = node.boundsInRoot
        return seen.height >= node.size.height - 1f && seen.width >= node.size.width - 1f &&
            seen.top >= statusDp * rule.density.density - 1f && seen.bottom <= keyboardTop + 1f
    }

    private fun revealAboveKeyboard(target: SemanticsNodeInteraction, top: Float) {
        runCatching { target.performScrollTo() }
        val node = target.fetchSemanticsNode()
        if (node.boundsInRoot.bottom <= top + 1f) return
        val area = generateSequence(node.parent) { it.parent }.firstOrNull {
            it.config.contains(SemanticsProperties.VerticalScrollAxisRange) &&
                it.config.contains(SemanticsActions.ScrollBy)
        } ?: return
        val scroll = rule.onNode(SemanticsMatcher("field scroll area") { it.id == area.id }, useUnmergedTree = true)
        val distance = node.positionInRoot.y + node.size.height - top
        scroll.performSemanticsAction(SemanticsActions.ScrollBy) { it(0f, distance + 1f) }
        rule.waitForIdle()
    }
}
