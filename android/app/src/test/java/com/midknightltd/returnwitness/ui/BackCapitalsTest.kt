package com.midknightltd.returnwitness.ui

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.text.TextLayoutResult
import com.midknightltd.returnwitness.logic.TestShared
import kotlin.test.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

// The header's Back and Close are set in capitals, as the boards draw them (BACK, HOME). Only the drawn letters change:
// a screen reader and a test still find the words as written ("Back", "Close").
@RunWith(RobolectricTestRunner::class)
class BackCapitalsTest {
    @get:Rule val rule = createComposeRule()

    private fun drawn(words: String, close: Boolean): String {
        TestShared.install()
        rule.setContent { BackButton(onClick = {}, close = close) }
        // Found by the words as written, which is what a screen reader and a test read.
        rule.onNodeWithText(words, useUnmergedTree = true).assertExists()
        rule.onNodeWithTag("btn:back").assertHasClickAction()
        val layouts = mutableListOf<TextLayoutResult>()
        rule.onNodeWithText(words, useUnmergedTree = true).fetchSemanticsNode().config[SemanticsActions.GetTextLayoutResult].action!!.invoke(layouts)
        return layouts.single().layoutInput.text.text
    }

    @Test fun backIsDrawnInCapitals() = assertEquals("BACK", drawn(S("common.back"), close = false))

    @Test fun closeIsDrawnInCapitals() = assertEquals("CLOSE", drawn(S("common.close"), close = true))
}
