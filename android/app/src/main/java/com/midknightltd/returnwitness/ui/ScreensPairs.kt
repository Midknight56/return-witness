package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import com.midknightltd.hybridkit.queue.JobStatus
import com.midknightltd.hybridkit.queue.CloudJob
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.logic.*
import kotlinx.coroutines.launch

@Composable
internal fun PairsScreen(core: Core, nav: NavState, id: String) {
    val ws by core.workspace.collectAsState()
    val rental = ws.rentals().find { it.id == id }
    val kit = rental?.let { kitForRental(ws.allKits(), it) }
    val pairs = pairObservations(id, ws.observations(id))
    val order = kit?.parts.orEmpty().flatMap { part -> part.views.map { part.part_id to it } }
    val sorted = pairs.sortedBy { order.indexOf(it.part_id to it.view) }
    var index by rememberSaveable { mutableIntStateOf(0) }
    var zoom by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val kitJob = ObserveKitComparison(core, id)
    ScreenFrame(title = S("pair.title"), onBack = { nav.systemBack() }) {
        val pair = sorted.getOrNull(index)
        if (pair == null) RwText(S("pair.no_pair"))
        else {
            kit?.parts?.find { it.part_id == pair.part_id }?.let { SectionTitle(it.label) }
            RwText(viewWords(pair.view))
            if (pair.out == null || pair.back == null) RwText(S("pair.no_pair"))
            PairViews(core, pair)
            Row(horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                ActionButton(S("pair.previous"), false, Modifier.weight(1f), enabled = index > 0 && !busy) { index--; message = null }
                ActionButton(S("pair.next"), false, Modifier.weight(1f), enabled = index < sorted.lastIndex && !busy) { index++; message = null }
            }
            RwButton(S("pair.zoom"), enabled = pair.out?.photo_local_id != null || pair.back?.photo_local_id != null) { zoom = true }
            if (zoom) ThemedDialog(onDismissRequest = { zoom = false },
                title = { SectionTitle(S("pair.zoom")) },
                text = { PairViews(core, pair, zoom = true) },
                confirmButton = { QuietButton(S("common.close"), onClick = { zoom = false }) })
            if (rental?.state == RentalState.BACK) RwButton(S("compare.part"), enabled = !busy && pair.back != null) {
                busy = true
                scope.launch {
                    try {
                        message = if (core.comparePart(id, pair)) null else S("reason.part_compare_refused")
                    } finally {
                        busy = false
                    }
                }
            }
        }
        if (rental?.state == RentalState.BACK) RwButton(S("compare.kit"), enabled = !busy) {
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
            JobStatus.WAITING -> RwText(S("wait.signal"))
            JobStatus.RUNNING -> RwText(S("common.reading"))
            JobStatus.WAITING_QUOTA -> RwText(S("ledger.on_phone"))
            JobStatus.FAILED, JobStatus.BLOCKED, JobStatus.SUPERSEDED -> RwText(S("reason.kit_compare_refused"))
            else -> Unit
        }
        message?.let { RwText(it) }
        RwButton(S("missing.title"), primary = true, enabled = !busy) { nav.advance(Screen.Missing(id)) }
    }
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

@Composable
internal fun PairViews(core: Core, pair: ObservationPair, zoom: Boolean = false) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
            ObservationView(core, pair.out, S("pair.out"), S("pair.no_out"), zoom)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
            ObservationView(core, pair.back, S("pair.back"), S("pair.no_back"), zoom)
        }
    }
}

@Composable
private fun ObservationView(core: Core, record: Observation?, title: String, empty: String, zoom: Boolean) {
    SectionTitle(title)
    if (record?.confirmed == null) RwText(empty)
    else {
        StoredPicture(core, record.photo_local_id, title, zoom = zoom)
        if (record.confirmed.label_text.isNotEmpty()) RwText(record.confirmed.label_text)
        if (record.confirmed.note.isNotEmpty()) RwText(record.confirmed.note)
        RwText(S(if (record.confirmed.present) "capture.present" else "capture.absent"))
    }
}
