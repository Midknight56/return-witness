package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.unit.dp
import com.midknightltd.returnwitness.logic.TestShared
import kotlin.test.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w320dp-h640dp", fontScale = 2f)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class HintFieldRoomTest {
    @get:Rule val rule = createComposeRule()

    // At 320 dp, the box's 12 dp side insets leave 296 dp; the 8 dp text insets leave 280 dp.
    // Type.body's 24 sp line height becomes 48 dp at 2x, so three lines need 144 dp. The old
    // 48 dp minimum lets the field grow to the text height but adds no room above or below it.
    @Test fun wrappedTextHasTwelveDpAboveAndBelowInsideTheBorder() {
        TestShared.install()
        val label = S("shop_setup.shop_name")
        val value = "North Road Tool Hire and Industrial Equipment Service Centre"
        rule.setContent {
            androidx.compose.foundation.layout.Box(Modifier.width(320.dp)) {
                HintField(
                    label = label,
                    value = value,
                    onValueChange = {},
                    placeholder = S.nameHint(),
                    modifier = Modifier.testTag("shop-name-field"),
                )
            }
        }

        val textNode = rule.onNodeWithText(value, useUnmergedTree = true).fetchSemanticsNode()
        val layouts = mutableListOf<androidx.compose.ui.text.TextLayoutResult>()
        textNode.config[SemanticsActions.GetTextLayoutResult].action?.invoke(layouts)
        assertTrue(layouts.single().lineCount >= 3, "Test value should wrap to at least three lines")

        // The border starts 6 dp below the label and ends at the bottom of the field.
        val field = rule.onNodeWithTag("shop-name-field", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val labelBounds = rule.onNodeWithText(label, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val density = rule.density.density
        val labelGap = with(rule.density) { 6.dp.roundToPx() }
        val room = (field.bottom - labelBounds.bottom - labelGap - layouts.single().size.height) / density
        assertTrue(room >= 24f, "The box has only $room dp of room around the text (needs 12 above and 12 below)")
    }
}
