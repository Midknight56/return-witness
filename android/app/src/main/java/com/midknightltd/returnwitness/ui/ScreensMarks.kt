package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.*
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.logic.*

internal fun markStatusWords(status: MarkStatus) = S(when (status) {
    MarkStatus.known -> "mark.status.known"
    MarkStatus.new -> "mark.status.new"
    MarkStatus.unsure -> "mark.status.unsure"
})

internal fun markKindWords(kind: MarkKind) = S(when (kind) {
    MarkKind.SCRATCH -> "mark.kind.scratch"
    MarkKind.DENT -> "mark.kind.dent"
    MarkKind.CRACK -> "mark.kind.crack"
    MarkKind.MISSING_PIECE -> "mark.kind.missing_piece"
    MarkKind.DIRT -> "mark.kind.dirt"
    MarkKind.OTHER -> "mark.kind.other"
})

@Composable
internal fun MarksScreen(core: Core, nav: NavState, id: String) {
    val ws by core.workspace.collectAsState()
    val rental = ws.rentals().find { it.id == id }
    val kit = rental?.let { kitForRental(ws.allKits(), it) }
    ObserveKitComparison(core, id)
    val marks = ws.marks(id).filter { it.first_seen == Phase.BACK }
    ScreenFrame(title = S("marks.title"), onBack = { nav.systemBack() }) {
        if (marks.isEmpty()) RwText(S("marks.empty"))
        marks.forEach { mark -> key(mark.id) {
            var note by remember(ws.markReviewNote(mark)) { mutableStateOf(ws.markReviewNote(mark)) }
            var failed by remember { mutableStateOf(false) }
            val editable = rental?.state == RentalState.BACK
            CardBox {
                Column(verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                    kit?.parts?.find { it.part_id == mark.part_id }?.let { SectionTitle(it.label) }
                    AdaptiveTableRow(markKindWords(mark.kind), mark.text)
                    RwText(markStatusWords(mark.status))
                    if (editable) {
                        Column(verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                            RwField(S("marks.note"), note) { note = it.take(ReturnRules.returnLimit("confirmed_note_max")) }
                            if (failed) ErrorLine(S("err.save"))
                            MarkStatus.entries.forEach { status ->
                                RwButton(markStatusWords(status), primary = status == mark.status, onClick = { failed = !core.reviewMark(id, mark.id, status, note) })
                            }
                        }
                    } else if (note.isNotEmpty()) AdaptiveTableRow(S("marks.note"), note)
                }
            }
        } }
        if (rental?.state == RentalState.BACK) {
            RwButton(S("sign.back"), primary = true) { nav.advance(Screen.SignOff(id, Phase.BACK)) }
        } else if (rental?.state == RentalState.CLOSED) {
            RwButton(S("packet.title"), primary = true) { nav.advance(Screen.Packet(id)) }
        }
    }
}
