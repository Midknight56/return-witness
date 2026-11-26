package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.midknightltd.hybridkit.base.SignInState
import com.midknightltd.hybridkit.gate.GateState
import com.midknightltd.hybridkit.queue.JobStatus
import com.midknightltd.hybridkit.queue.CloudJob
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.logic.*
import kotlinx.coroutines.launch

@Composable
internal fun PairsScreen(core: Core, nav: NavState, id: String) {
    val ws by core.workspace.collectAsState()
    val online by core.env.signal.online.collectAsState()
    val account by core.env.account.state.collectAsState()
    val gate by core.gate.state.collectAsState()
    val deviceReady = gate is GateState.Ready
    val partRefused = S("reason.part_compare_refused")
    val rental = ws.rentals().find { it.id == id }
    val kit = rental?.let { kitForRental(ws.allKits(), it) }
    val pairs = pairObservations(id, ws.observations(id))
    val order = kit?.parts.orEmpty().flatMap { part -> part.views.map { part.part_id to it } }
    val sorted = pairs.sortedBy { order.indexOf(it.part_id to it.view) }
    var index by rememberSaveable { mutableIntStateOf(0) }
    var zoom by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var notices by remember { mutableStateOf(emptyList<String>()) }
    val scope = rememberCoroutineScope()
    var answerSide by remember { mutableStateOf<com.midknightltd.returnwitness.logic.Side?>(null) }
    val kitJob = ObserveKitComparison(core, id)
    ScreenFrame(
        title = S("pair.title"), onBack = { nav.systemBack() },
        bottom = { RwButton(S("missing.title"), primary = true, enabled = !busy, icon = "arrow_forward") { nav.advance(Screen.Missing(id)) } },
    ) {
        val pair = sorted.getOrNull(index)
        if (pair == null) RwText(S("pair.no_pair"))
        else {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                RwTool(S("pair.zoom"), "zoom_in", enabled = pair.out?.photo_local_id != null || pair.back?.photo_local_id != null) { zoom = true }
            }
            val skipped = notCountedIds(ws.observations(id), ws.revisions(id))
            RwCard {
                RwHead(kit?.parts?.find { it.part_id == pair.part_id }?.label.orEmpty(), viewWords(pair.view))
                if (pair.out == null || pair.back == null) RwText(S("pair.no_pair"))
                PairViews(core, pair, skipped)
                FlowRow(
                    Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween,
                    verticalArrangement = Arrangement.spacedBy(Tokens.gap),
                ) {
                    StepLink(S("pair.previous"), before = "chevron_left", enabled = index > 0 && !busy) {
                        index--
                        message = null
                        notices = emptyList()
                    }
                    StepLink(S("pair.next"), after = "chevron_right", enabled = index < sorted.lastIndex && !busy) {
                        index++
                        message = null
                        notices = emptyList()
                    }
                }
            }
            if (zoom) ThemedDialog(
                onDismissRequest = { zoom = false },
                title = { SectionTitle(S("pair.zoom")) },
                text = { PairViews(core, pair, skipped, zoom = true) },
                confirmButton = { QuietButton(S("common.close"), onClick = { zoom = false }) },
                scrollAtLargeText = true,
            )
            if (rental?.state == RentalState.BACK) {
                FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap), verticalArrangement = Arrangement.spacedBy(Tokens.gap), maxItemsInEachRow = 2) {
                    ActionButton(S("compare.part"), false, Modifier.weight(1f), enabled = !busy && pair.back?.let { it.id !in notCountedIds(listOf(it), ws.revisions(id)) } == true) {
                        busy = true
                        notices = emptyList()
                        scope.launch {
                            try {
                                answerSide = null
                                message = if (core.comparePart(id, pair, report = { notices = it }) { answerSide = it })
                                    null else S("reason.part_compare_refused")
                            } finally {
                                busy = false
                            }
                        }
                    }
                    ActionButton(S("compare.kit"), false, Modifier.weight(1f), enabled = !busy) {
                        busy = true
                        notices = emptyList()
                        scope.launch {
                            try {
                                message = if (core.compareKit(id) == null) S("reason.kit_compare_refused") else null
                            } finally {
                                busy = false
                            }
                        }
                    }
                }
            }
        }
        if (rental?.state == RentalState.BACK) ReadModelCard(core, gate, busy, onType = {
            nav.to(Screen.Capture(id, Phase.BACK, pair?.let { it.part_id to it.view }))
        })
        if (pair == null && rental?.state == RentalState.BACK) RwButton(S("compare.kit"), enabled = !busy) {
            busy = true
            scope.launch {
                try {
                    message = if (core.compareKit(id) == null) S("reason.kit_compare_refused") else null
                } finally {
                    busy = false
                }
            }
        }
        when (kitJob?.status) {
            JobStatus.WAITING -> RwText(comparisonWaitingWords(online, account is SignInState.SignedIn, kitJob.lastError))
            JobStatus.RUNNING -> RwText(S("common.reading"))
            JobStatus.WAITING_QUOTA -> RwText(S("ledger.on_phone"))
            JobStatus.FAILED, JobStatus.BLOCKED, JobStatus.SUPERSEDED -> RwText(S("reason.kit_compare_refused"))
            else -> Unit
        }
        message?.takeIf { deviceReady || it != partRefused }?.let { RwText(it) }
        ReadNotices(notices)
        AnswerChip(answerSide)
    }
}

@Composable
internal fun ReadNotices(notices: List<String>) {
    notices.forEach { RwText(it) }
}

@Composable
internal fun ObserveKitComparison(core: Core, id: String): CloudJob? {
    val jobs by remember(core) { core.env.jobStore.observe() }.collectAsState(initial = emptyList())
    val job = jobs.filter { it.kind == F4 && it.target == id }.maxByOrNull { it.updatedAt }
    LaunchedEffect(job) {
        if (job?.status == JobStatus.DONE) core.applyKitComparison(job)
    }
    return job
}

/** Out and Back side by side as two slots; they stack when there is no room (320 dp with the largest text). */
@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
internal fun PairViews(core: Core, pair: ObservationPair, skipped: Set<String>, zoom: Boolean = false) = BoxWithConstraints(Modifier.fillMaxWidth()) {
    // A chip is one line ("Present 1" never breaks inside it): when the widest chip has no room in half the row, the
    // two slots stack, each the full width.
    val measurer = androidx.compose.ui.text.rememberTextMeasurer()
    val style = Type.smallBold
    val density = androidx.compose.ui.platform.LocalDensity.current
    val chipWidth = listOfNotNull(pair.out, pair.back).maxOfOrNull { record ->
        val words = chipWords(record, record.id in skipped) ?: return@maxOfOrNull 0.dp
        with(density) { measurer.measure(words, style, softWrap = false).size.width.toDp() + 16.sp.toDp() } + ChipExtra
    } ?: 0.dp
    val half = (maxWidth - Tokens.gap) / 2 - Tokens.gap * 2 - Tokens.hairline * 2
    FlowRow(
        Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap),
        verticalArrangement = Arrangement.spacedBy(Tokens.gap), maxItemsInEachRow = if (chipWidth <= half) 2 else 1,
    ) {
        RwSlot(Modifier.weight(1f).fillMaxRowHeight()) { ObservationView(core, pair.out, pair.out?.id in skipped, S("pair.out"), S("pair.no_out"), zoom) }
        RwSlot(Modifier.weight(1f).fillMaxRowHeight()) { ObservationView(core, pair.back, pair.back?.id in skipped, S("pair.back"), S("pair.no_back"), zoom) }
    }
}

@Composable
private fun ObservationView(core: Core, record: Observation?, skipped: Boolean, title: String, empty: String, zoom: Boolean) {
    Text(title.uppercase(), style = Type.heading, color = Tokens.p.secondText, modifier = Modifier.asWritten(title))
    if (record?.confirmed == null) RwText(empty)
    else {
        StoredPicture(core, record.photo_local_id, title, zoom = zoom)
        if (record.confirmed.label_text.isNotEmpty()) RwText(record.confirmed.label_text)
        if (record.confirmed.note.isNotEmpty()) NoteChip(record.confirmed.note)
        val words = chipWords(record, skipped).orEmpty()
        if (skipped) RwTag(words) else if (record.confirmed.present) PresentChip(words) else MissingChip(words)
    }
}

/** The words of an observation's chip: Present 1, Missing 0, or Skipped for a view that was not counted. */
@Composable
private fun chipWords(record: Observation, skipped: Boolean): String? = record.confirmed?.let {
    if (skipped) S("capture.skipped") else "${S(if (it.present) "capture.present" else "capture.absent")} ${it.count}"
}
