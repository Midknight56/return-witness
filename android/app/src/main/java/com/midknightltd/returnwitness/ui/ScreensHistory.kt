package com.midknightltd.returnwitness.ui

import androidx.compose.runtime.*
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.logic.*

@Composable
internal fun HistoryScreen(core: Core, nav: NavState) {
    val ws by core.workspace.collectAsState()
    val closed = ws.rentals().filter { it.state == RentalState.CLOSED }.sortedByDescending { it.back_at }
    val kits = ws.allKits()
    var tag by remember { mutableStateOf("") }
    val clean = tag.trim()
    val matching = closed.mapNotNull { rental ->
        val kit = kitForRental(kits, rental) ?: return@mapNotNull null
        val parts = kit.parts.filter { part -> part.asset_tag?.equals(clean, ignoreCase = true) == true }
        if (clean.isEmpty() || parts.isNotEmpty()) Triple(rental, kit, parts) else null
    }
    ScreenFrame(title = S("history.title"), onBack = { nav.systemBack() }) {
        RwField(S("history.search"), tag) { tag = it }
        SectionTitle(S(if (clean.isEmpty()) "history.closed" else "history.marks"))
        if (matching.isEmpty()) RwText(S(if (clean.isEmpty()) "history.empty" else "history.no_matches"))
        matching.forEach { (rental, kit, parts) ->
            RwRecordRow(kit.name, Format.date(rental.back_at ?: rental.out_at)) { nav.to(Screen.Packet(rental.id)) }
            if (clean.isNotEmpty()) {
                val ids = parts.map(Part::part_id).toSet()
                ws.marks(rental.id).filter { it.part_id in ids }.sortedByDescending { it.created_at }.forEach { mark ->
                    AdaptiveTableRow(mark.text, markStatusWords(mark.status))
                }
            }
        }
    }
}
