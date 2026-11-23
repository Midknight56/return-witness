package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.logic.*

@Composable
internal fun MissingScreen(core: Core, nav: NavState, id: String) {
    val ws by core.workspace.collectAsState()
    val rental = ws.rentals().find { it.id == id }
    val kit = rental?.let { kitForRental(ws.allKits(), it) }
    val count = if (rental != null && kit != null) countReturn(kit, rental, ws.observations(id)) else null
    ScreenFrame(title = S("missing.title"), onBack = { nav.systemBack() }) {
        if (count == null || kit == null) {
            RwText(S("desk.empty"))
            return@ScreenFrame
        }
        AdaptiveTableRow(S("missing.expected"), count.counts.expected.toString(), numeric = true)
        AdaptiveTableRow(S("missing.counted_out"), count.counts.out.toString(), numeric = true)
        AdaptiveTableRow(S("missing.counted_back"), count.counts.back.toString(), numeric = true)
        if (count.missing.isEmpty()) RwText(S("missing.none"))
        val missing = count.missing.associateBy { it.part_id }
        kit.parts.forEach { part ->
            key(part.part_id) {
                val row = missing[part.part_id]
                FoamSlot(empty = row != null) {
                    SectionTitle(part.label)
                    if (row != null) {
                        RwText(S("missing.line", "n" to row.missing))
                        if (rental.state == RentalState.BACK) {
                            var writing by remember { mutableStateOf(false) }
                            var note by remember { mutableStateOf("") }
                            var failed by remember { mutableStateOf(false) }
                            if (!writing) RwButton(S("missing.mark_found_late")) { writing = true }
                            else {
                                RwField(S("missing.found_note"), note) { note = it.take(ReturnRules.returnLimit("confirmed_note_max")) }
                                if (failed) ErrorLine(S("err.save"))
                                RwButton(S("missing.found_late"), enabled = note.isNotBlank()) {
                                    if (core.markFound(id, part, note)) { writing = false; note = "" } else failed = true
                                }
                            }
                        }
                    }
                }
            }
        }
        RwButton(S("marks.title"), primary = true) { nav.advance(Screen.Marks(id)) }
    }
}

@Composable
internal fun FoamSlot(empty: Boolean, content: @Composable ColumnScope.() -> Unit) {
    val pal = Tokens.p
    val outline = if (empty) pal.error else pal.line
    val border = Modifier.drawBehind {
        val stroke = Tokens.outline.toPx()
        drawRoundRect(outline, topLeft = Offset(stroke / 2, stroke / 2),
            size = Size(size.width - stroke, size.height - stroke), cornerRadius = CornerRadius(Tokens.corner.toPx()),
            style = Stroke(stroke, pathEffect = if (empty) PathEffect.dashPathEffect(floatArrayOf(7.dp.toPx(), 6.dp.toPx())) else null))
    }
    Column(Modifier.fillMaxWidth().background(if (empty) pal.background else pal.surface).then(border).padding(Tokens.gap),
        verticalArrangement = Arrangement.spacedBy(Tokens.inner), content = content)
}
