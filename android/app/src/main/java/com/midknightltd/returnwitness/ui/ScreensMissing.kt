package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.logic.*

@Composable
internal fun MissingScreen(core: Core, nav: NavState, id: String) {
    val ws by core.workspace.collectAsState()
    val rental = ws.rentals().find { it.id == id }
    val kit = rental?.let { kitForRental(ws.allKits(), it) }
    val count = if (rental != null && kit != null) countReturn(kit, rental, ws.observations(id), ws.revisions(id)) else null
    val skipped = if (rental != null && kit != null) notCountedParts(kit, rental, ws.observations(id), ws.revisions(id)) else emptyList()
    ScreenFrame(
        title = S("missing.title"), onBack = { nav.systemBack() },
        bottom = { RwButton(S("marks.title"), primary = true, icon = "arrow_forward") { nav.advance(Screen.Marks(id)) } },
    ) {
        if (count == null || kit == null) {
            RwText(S("desk.empty"))
            return@ScreenFrame
        }
        val missing = count.missing.associateBy { it.part_id }
        // The three counts and the tray itself: a lime slot for each part that is back, a dashed one for each that is not.
        RwCard {
            FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap), verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                CountCell(count.counts.expected, S("missing.expected"), false)
                CountCell(count.counts.out, S("missing.counted_out"), false)
                CountCell(count.counts.back, S("missing.counted_back"), count.missing.isNotEmpty())
            }
            if (count.missing.isEmpty() && skipped.isEmpty()) RwText(S("missing.none"))
            // The slots that are back come first, then the empty ones, as the board draws the tray. A part whose
            // return was skipped is neither.
            val uncounted = skipped.filter { it.phase == Phase.BACK }.map { it.part_id }.toSet()
            Tray(kit.parts.map { if (it.part_id in uncounted) null else missing[it.part_id] == null }
                .sortedBy { when (it) { true -> 0; false -> 1; null -> 2 } })
        }
        skipped.forEach { RwCard { RwText(skippedLine(it.label, it.phase.name.lowercase())) } }
        kit.parts.forEach { part ->
            val row = missing[part.part_id] ?: return@forEach
            key(part.part_id) {
                RwSlot(empty = true) {
                    Text(part.label, style = Type.heading, color = Tokens.p.text)
                    MissingLine(S("missing.line", "n" to row.missing))
                    if (rental.state == RentalState.BACK) {
                        var writing by remember { mutableStateOf(false) }
                        var note by remember { mutableStateOf("") }
                        var failed by remember { mutableStateOf(false) }
                        if (!writing) RwButton(S("missing.mark_found_late")) { writing = true }
                        else Column(verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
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
}

/** A large count with its words under it; the short count is magenta with an icon, so colour is not the only sign. */
@Composable
private fun CountCell(n: Int, words: String, short: Boolean) {
    val pal = Tokens.p
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(n.toString(), style = Type.hero, color = if (short) pal.error else pal.text)
            if (short) AppIcon("error", tint = pal.error, size = 24.sp)
        }
        Text(words, style = Type.smallBold, color = if (short) pal.error else pal.secondText)
    }
}

/** The tray: one slot for each part. Back is lime with a tick; missing is a dashed slot; skipped is a quiet dashed one. */
@Composable
private fun Tray(back: List<Boolean?>) {
    val pal = Tokens.p
    val shape = RoundedCornerShape(Tokens.inner + 2.dp)
    FlowRow(
        Modifier.testTag("tray").fillMaxWidth().clip(shape).background(pal.foam).border(Tokens.hairline, pal.shade.copy(alpha = 0.25f), shape).padding(Tokens.inner),
        horizontalArrangement = Arrangement.spacedBy(Tokens.inner), verticalArrangement = Arrangement.spacedBy(Tokens.inner), maxItemsInEachRow = 4,
    ) {
        back.forEach { present ->
            val slot = Modifier.testTag("tray:slot").weight(1f).heightIn(min = 40.dp).clip(RoundedCornerShape(Tokens.inner))
            if (present == null) Box(slot.dashedBox(pal.secondText, 2.dp, Tokens.inner + 2.dp))
            else if (present) Box(slot.background(pal.slot).border(Tokens.hairline, pal.shade.copy(alpha = 0.5f), RoundedCornerShape(Tokens.inner)), contentAlignment = Alignment.Center) {
                AppIcon("check", tint = pal.slotText, size = 16.sp)
            } else Box(slot.dashedBox(pal.error, 2.dp, Tokens.inner + 2.dp))
        }
        // Fill the last row with empty room, so a short tray keeps the board's slot size (a grid of 4), not wide slots.
        repeat((4 - back.size % 4) % 4) { Spacer(Modifier.weight(1f)) }
    }
}

/** 1 missing: magenta words with an icon. */
@Composable
private fun MissingLine(words: String) {
    val pal = Tokens.p
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        AppIcon("error", tint = pal.error, size = 16.sp)
        Text(words, style = Type.smallBold, color = pal.error)
    }
}

@Composable
internal fun FoamSlot(empty: Boolean, content: @Composable ColumnScope.() -> Unit) = RwSlot(empty = empty, content = content)
