package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.logic.*

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun HomeScreen(core: Core, nav: NavState) {
    val loadProblem by core.loadProblem.collectAsState()
    val ws by core.workspace.collectAsState()
    ScreenFrame(title = S("home.title"), modifier = Modifier.testTag("home-screen")) {
        if (loadProblem != null) {
            ErrorLine(S("err.load"))
            RwButton(S("common.retry"), primary = true) { core.reload() }
        } else {
            SectionTitle(S("desk.title"))
            ws.shopSettings()?.shop_name?.let { RwText(it) }
            RwButton(S("desk.new_rental"), primary = true) { nav.to(Screen.NewRental) }
            FlowRow(
                Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap),
                verticalArrangement = Arrangement.spacedBy(Tokens.gap),
                maxItemsInEachRow = if (LocalDensity.current.fontScale > 1.3f) 1 else 2,
            ) {
                ActionButton(S("kits.title"), false, Modifier.weight(1f)) { nav.to(Screen.Kits) }
                ActionButton(S("history.title"), false, Modifier.weight(1f)) { nav.to(Screen.History) }
            }
            val rentals = ws.rentals().sortedBy { it.due_at }
            if (rentals.isEmpty()) RwText(S("home.empty"))
            val open = rentals.filter { it.state != RentalState.CLOSED }
            val due = open.filter { Format.day(it.due_at) <= core.today() || it.state == RentalState.BACK }
            DeskGroup(S("desk.out"), S("desk.out_empty"), open - due.toSet(), ws.allKits(), nav)
            DeskGroup(S("desk.due_back"), S("desk.due_back_empty"), due, ws.allKits(), nav)
            DeskGroup(S("desk.closed"), S("desk.closed_empty"), rentals.filter { it.state == RentalState.CLOSED }, ws.allKits(), nav)
        }
    }
}

@Composable
private fun DeskGroup(title: String, empty: String, rentals: List<Rental>, kits: List<Kit>, nav: NavState) {
    SectionTitle(title)
    if (rentals.isEmpty()) RwText(empty)
    rentals.forEach { r ->
        val kit = kitForRental(kits, r)
        RwRecordRow(kit?.name ?: S("rental.kit"), Format.date(r.due_at)) { nav.to(Screen.RentalDesk(r.id)) }
    }
}

@Composable
internal fun NewRentalScreen(core: Core, nav: NavState) {
    val ws by core.workspace.collectAsState()
    val kits = ws.latestKits()
    var chosen by remember { mutableStateOf<String?>(kits.firstOrNull()?.id) }
    var date by remember { mutableStateOf(core.today()) }
    var failed by remember { mutableStateOf(false) }
    ScreenFrame(title = S("desk.new_rental"), onBack = { nav.systemBack() }) {
        if (kits.isEmpty()) {
            RwText(S("kits.empty"))
            RwButton(S("kits.new"), primary = true) { nav.to(Screen.KitEditor()) }
        } else {
            ChoiceRow(S("rental.kit"), kits.map { it.id to it.name }, selected = chosen ?: kits.first().id,
                onSelect = { chosen = it; failed = false })
            RwField(S("rental.due_at"), date) { date = it; failed = false }
            if (failed) ErrorLine(S("common.real_date"))
            RwButton(S("rental.open"), primary = true) {
                val r = core.openRental(chosen ?: kits.first().id, date)
                if (r == null) failed = true
                else nav.advance(Screen.Capture(r.id, Phase.OUT))
            }
        }
    }
}

@Composable
internal fun RentalDeskScreen(core: Core, nav: NavState, id: String) {
    val ws by core.workspace.collectAsState()
    val rental = ws.rentals().find { it.id == id }
    val kit = rental?.let { kitForRental(ws.allKits(), it) }
    var failed by remember { mutableStateOf(false) }
    ScreenFrame(title = kit?.name ?: S("rental.kit"), onBack = { nav.systemBack() }) {
        if (rental == null || kit == null) {
            RwText(S("desk.empty"))
            return@ScreenFrame
        }
        AdaptiveTableRow(S("rental.out_at"), Format.date(rental.out_at), keepValueWhole = true)
        AdaptiveTableRow(S("rental.due_at"), Format.date(rental.due_at), keepValueWhole = true)
        rental.back_at?.let { AdaptiveTableRow(S("rental.back_at"), Format.date(it), keepValueWhole = true) }
        // The one filled button is the next step: check out until both have signed, then the return.
        val checkedOut = rental.signed.out_staff != null && rental.signed.out_renter != null
        if (rental.state == RentalState.OUT) {
            RwButton(S("capture.out_title"), primary = !checkedOut) { nav.to(Screen.Capture(id, Phase.OUT)) }
            RwButton(S("sign.out")) { nav.to(Screen.SignOff(id, Phase.OUT)) }
        }
        if (rental.state != RentalState.CLOSED) {
            RwButton(S("capture.back_title"), primary = rental.state == RentalState.BACK || checkedOut) {
                if (core.beginReturn(id)) nav.to(Screen.Capture(id, Phase.BACK)) else failed = true
            }
        }
        if (rental.state != RentalState.OUT) {
            RwButton(S("pair.title")) { nav.to(Screen.Pairs(id)) }
            RwButton(S("missing.title")) { nav.to(Screen.Missing(id)) }
            RwButton(S("marks.title")) { nav.to(Screen.Marks(id)) }
            if (rental.state == RentalState.BACK) RwButton(S("sign.back")) { nav.to(Screen.SignOff(id, Phase.BACK)) }
            RwButton(S("packet.title"), primary = rental.state == RentalState.CLOSED) { nav.to(Screen.Packet(id)) }
        }
        if (failed) ErrorLine(S("err.save"))
    }
}

@Composable
internal fun RwButton(text: String, primary: Boolean = false, enabled: Boolean = true, icon: String? = null, onClick: () -> Unit) =
    ActionButton(text, primary, Modifier.fillMaxWidth(), enabled, icon, onClick)

@Composable
internal fun RwText(value: String) = Text(value, style = Type.body, color = Tokens.p.text)

@Composable
internal fun RwField(label: String, value: String, update: (String) -> Unit) =
    HintField(label, value = value, onValueChange = update, placeholder = "")
