package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Checkbox
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.logic.*

private data class PartDraft(val id: String, val label: String, val qty: String, val tag: String, val views: List<View>) {
    fun toPart(): Part? = qty.toIntOrNull()?.let { count ->
        Part(id, label.trim(), count, tag.trim().ifEmpty { null }, views)
    }
}

internal fun viewWords(view: View) = S(when (view) {
    View.FRONT -> "view.front"
    View.BACK -> "view.back"
    View.LABEL -> "view.label"
    View.OTHER -> "view.other"
})

@Composable
internal fun KitEditorScreen(core: Core, nav: NavState, id: String?) {
    val ws by core.workspace.collectAsState()
    val kit = ws.latestKits().find { it.id == id }
    fun blank() = PartDraft(core.newId(), "", "1", "", listOf(View.FRONT))
    var name by remember(id) { mutableStateOf(kit?.name.orEmpty()) }
    val parts = remember(id) {
        mutableStateListOf<PartDraft>().apply {
            addAll(kit?.parts?.map { PartDraft(it.part_id, it.label, it.qty.toString(), it.asset_tag.orEmpty(), it.views) } ?: listOf(blank()))
        }
    }
    var failed by remember { mutableStateOf(false) }
    val min = ReturnRules.returnLimit("part_count_min")
    val max = ReturnRules.returnLimit("part_count_max")
    val quantity = ReturnRules.returnLimit("part_qty_min")..ReturnRules.returnLimit("part_qty_max")
    val isInUse = kit != null && ws.rentals().any { r ->
        r.kit_id == kit.kit_id && r.kit_version == kit.version && r.state != RentalState.CLOSED
    }
    ScreenFrame(title = S(if (id == null) "kit.new_title" else "kit.edit_title"), onBack = { nav.systemBack() }) {
        if (id != null && kit == null) {
            RwText(S("kits.empty"))
            return@ScreenFrame
        }
        if (isInUse) RwText(S("kit.in_use"))
        RwField(S("kit.name"), name) { name = it.take(ReturnRules.returnLimit("kit_name_max")); failed = false }
        SectionTitle(S("kit.parts"))
        parts.forEachIndexed { index, part -> key(part.id) {
            fun change(next: PartDraft) { parts[index] = next; failed = false }
            CardBox {
                Column(verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                    RwField(S("kit.part_label"), part.label) { change(part.copy(label = it.take(60))) }
                    RwField(S("kit.quantity"), part.qty) { change(part.copy(qty = it.filter(Char::isDigit).take(2))) }
                    RwField(S("kit.asset_tag"), part.tag) { change(part.copy(tag = it.take(40))) }
                    SectionTitle(S("kit.views"))
                    ViewChecks(part.views) { view ->
                        change(part.copy(views = if (view in part.views) part.views - view else part.views + view))
                    }
                    RwButton(S("kit.remove_part"), enabled = parts.size > min) { parts.removeAt(index) }
                }
            }
        } }
        RwButton(S("kit.add_part"), enabled = parts.size < max) { parts.add(blank()) }
        if (failed) ErrorLine(S("err.save"))
        val valid = name.isNotBlank() && parts.size in min..max &&
            parts.all { it.label.isNotBlank() && it.views.isNotEmpty() && it.qty.toIntOrNull()?.let(quantity::contains) == true }
        RwButton(S("kit.save"), primary = true, enabled = valid) {
            if (core.saveKit(id, name, parts.mapNotNull(PartDraft::toPart)) == null) failed = true
            else nav.systemBack()
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ViewChecks(selected: List<View>, onToggle: (View) -> Unit) {
    FlowRow(
        modifier = Modifier.padding(bottom = Tokens.gap - Tokens.inner),
        horizontalArrangement = Arrangement.spacedBy(Tokens.gap),
        verticalArrangement = Arrangement.spacedBy(Tokens.gap),
    ) {
        View.entries.forEach { view ->
            Row(
                modifier = Modifier.heightIn(min = Tokens.touch)
                    .toggleable(view in selected, role = Role.Checkbox, onValueChange = { onToggle(view) })
                    .padding(end = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Checkbox(checked = view in selected, onCheckedChange = null)
                RwText(viewWords(view))
            }
        }
    }
}
