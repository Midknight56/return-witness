package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.unit.Constraints

/** At large text sizes, stack the buttons if either label needs more than half the row. */
@Composable
internal fun ButtonRow(content: @Composable (Modifier) -> Unit) {
    if (!largeText()) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(Tokens.gap),
        ) {
            content(Modifier.weight(1f))
        }
        return
    }

    Layout(content = { content(Modifier) }, modifier = Modifier.fillMaxWidth()) { buttons, constraints ->
        val width = constraints.maxWidth
        val gap = Tokens.gap.roundToPx()
        val gaps = gap * (buttons.size - 1).coerceAtLeast(0)
        val share = (width - gaps).coerceAtLeast(0) / buttons.size.coerceAtLeast(1)
        val sideBySide = buttons.all { it.maxIntrinsicWidth(Constraints.Infinity) <= share }
        val buttonWidth = if (sideBySide) share else width
        val placeables = buttons.map { it.measure(Constraints.fixedWidth(buttonWidth)) }
        val height = if (sideBySide) {
            placeables.maxOfOrNull { it.height } ?: 0
        } else {
            placeables.sumOf { it.height } + gaps
        }
        layout(width, height) {
            var offset = 0
            for (button in placeables) {
                if (sideBySide) {
                    button.placeRelative(offset, 0)
                    offset += button.width + gap
                } else {
                    button.placeRelative(0, offset)
                    offset += button.height + gap
                }
            }
        }
    }
}
