package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.logic.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
internal fun CaptureScreen(core: Core, nav: NavState, id: String, phase: Phase) {
    val ws by core.workspace.collectAsState()
    val rental = ws.rentals().find { it.id == id }
    val kit = rental?.let { kitForRental(ws.allKits(), it) }
    val slots = kit?.parts.orEmpty().flatMap { part -> part.views.map { part to it } }
    var index by rememberSaveable(id, phase) { mutableIntStateOf(0) }
    val current = slots.getOrNull(index)
    val title = S(if (phase == Phase.OUT) "capture.out_title" else "capture.back_title")
    ScreenFrame(title = title, onBack = { nav.systemBack() }) {
        if (current == null || kit == null) {
            RwText(S("desk.empty"))
            return@ScreenFrame
        }
        val active = if (phase == Phase.OUT) rental.state == RentalState.OUT else rental.state == RentalState.BACK
        if (!active) {
            RwButton(S("rental.open")) { nav.advance(Screen.RentalDesk(id)) }
            return@ScreenFrame
        }
        val (part, view) = current
        val rows = ws.observations(id)
        val pair = pairObservations(id, rows).find { it.part_id == part.part_id && it.view == view }
        val prior = if (phase == Phase.OUT) pair?.out else pair?.back
        val previousCount = rows.filter { it.phase == phase && it.part_id == part.part_id && it.confirmed != null }
            .maxByOrNull { it.at }?.confirmed?.count
        RwText("${index + 1} / ${slots.size}")
        FoamSlot(empty = prior?.confirmed?.present == false) {
            SectionTitle(part.label)
            RwText(viewWords(view))
        }
        key(part.part_id, view) {
            CaptureView(core, id, phase, kit.parts, part, view, pair, previousCount, prior?.let(ws::skipReason).orEmpty()) {
                if (index < slots.lastIndex) index++
                else if (phase == Phase.OUT) nav.advance(Screen.SignOff(id, phase))
                else nav.advance(Screen.Pairs(id))
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
            ActionButton(S("pair.previous"), false, Modifier.weight(1f), enabled = index > 0) { index-- }
            ActionButton(S("pair.next"), false, Modifier.weight(1f), enabled = prior != null) {
                if (index < slots.lastIndex) index++
                else if (phase == Phase.OUT) nav.advance(Screen.SignOff(id, phase))
                else nav.advance(Screen.Pairs(id))
            }
        }
    }
}

@Composable
private fun CaptureView(
    core: Core,
    id: String,
    phase: Phase,
    parts: List<Part>,
    part: Part,
    view: View,
    pair: ObservationPair?,
    previousCount: Int?,
    savedSkipReason: String,
    advance: () -> Unit,
) {
    val previous = if (phase == Phase.OUT) pair?.out else pair?.back
    val saved = previous?.confirmed
    var label by rememberSaveable { mutableStateOf(saved?.label_text.orEmpty()) }
    var note by rememberSaveable { mutableStateOf(saved?.note.orEmpty()) }
    var count by rememberSaveable { mutableStateOf((saved?.count ?: previousCount ?: part.qty).toString()) }
    var skip by rememberSaveable { mutableStateOf(savedSkipReason.isNotEmpty()) }
    var why by rememberSaveable { mutableStateOf(savedSkipReason) }
    var typed by rememberSaveable { mutableStateOf(saved != null) }
    var photo by remember { mutableStateOf<RentalPhoto?>(null) }
    var proposal by remember { mutableStateOf<PictureProposal?>(null) }
    var accepted by remember { mutableStateOf(emptyList<ProposedMark>()) }
    var noteMarks by remember { mutableStateOf(emptyList<NoteMark>()) }
    var picked by remember { mutableStateOf(emptyMap<Int, String>()) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val camera = rememberRentalCamera { result ->
        typed = true
        if (result == null) {
            message = S("reason.picture_refused")
        } else {
            busy = true
            photo = result
            skip = false
            message = null
            scope.launch {
                try {
                    proposal = core.pictureProposal(part.label, result.bitmap, result.jpeg.size)
                    accepted = proposal?.value?.marks.orEmpty().filter { mark ->
                        mark.text.isNotBlank() && mark.text.none(Char::isDigit)
                    }
                    proposal?.value?.label_text?.takeIf { it.isNotBlank() && it.none(Char::isDigit) }?.let { label = it }
                    message = S(if (proposal == null) "reason.picture_refused" else "capture.proposal_waiting")
                } finally {
                    busy = false
                }
            }
        }
    }
    if (phase == Phase.BACK) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                SectionTitle(S("capture.out_picture"))
                StoredPicture(core, pair?.out?.photo_local_id, S("capture.out_picture"), S("capture.no_out_picture"))
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                RwButton(S("capture.camera"), primary = true, enabled = !busy, onClick = camera)
                photo?.let { Picture(it.bitmap, S("pair.back")) }
            }
        }
    } else {
        RwButton(S("capture.camera"), primary = !typed, enabled = !busy, onClick = camera)
        photo?.let { Picture(it.bitmap, S("capture.out_picture")) }
    }
    if (photo == null && previous?.photo_local_id != null) {
        StoredPicture(core, previous.photo_local_id, S("capture.camera"))
    }
    RwButton(S("capture.type"), enabled = !busy) { typed = true; skip = false; message = S("capture.typed_path") }
    RwButton(S("capture.skip"), enabled = !busy) { skip = !skip; typed = true; message = null }
    if (busy) RwText(S("common.reading"))
    if (message != null) RwText(checkNotNull(message))
    if (saved != null) RwText(S(if (savedSkipReason.isEmpty()) "capture.confirmed" else "capture.skipped"))
    if (!typed) return

    val maxCount = ReturnRules.returnLimit("confirmed_count_max")
    val minCount = ReturnRules.returnLimit("confirmed_count_min")
    val n = count.toIntOrNull()
    if (skip) {
        RwField(S("capture.skip_reason"), why) { why = it.take(ReturnRules.returnLimit("confirmed_note_max")) }
    } else {
        proposal?.value?.`object`?.takeIf { it.isNotBlank() && it.none(Char::isDigit) }?.let {
            AdaptiveTableRow(S("capture.object"), it)
        }
        ChoiceRow(S("capture.count"), (minCount..minOf(maxOf(1, part.qty), 6)).map {
            it to if (it == 0) S("capture.absent") else it.toString()
        }, selected = n, onSelect = { count = it.toString() })
        RwField(S("kit.quantity"), count) { count = it.filter(Char::isDigit).take(2) }
        RwField(S("capture.label_text"), label) { label = it.take(ReturnRules.returnLimit("confirmed_label_max")) }
        RwField(S("capture.note"), note) {
            note = it.take(ReturnRules.returnLimit("confirmed_note_max"))
            noteMarks = emptyList()
            picked = emptyMap()
        }
        val proposals = proposal?.value?.marks.orEmpty().filter { it.text.isNotBlank() && it.text.none(Char::isDigit) }
        if (proposals.isNotEmpty()) {
            SectionTitle(S("capture.marks"))
            proposals.forEachIndexed { i, mark ->
                TickLine(mark.text, mark in accepted, "rw-proposed-$i") { keep ->
                    accepted = if (keep) accepted + mark else accepted - mark
                }
            }
        }
        RwButton(S("capture.marks"), enabled = !busy && note.isNotBlank()) {
            busy = true
            scope.launch {
                try {
                    val found = core.noteMarks(note, parts.map(Part::label))
                    noteMarks = found
                    picked = found.mapIndexedNotNull { i, mark ->
                        if (mark.needsPick) null else parts.singleOrNull { it.label == mark.partLabel }?.let { i to it.part_id }
                    }.toMap()
                    message = if (found.isEmpty()) S("reason.note_refused") else null
                } finally {
                    busy = false
                }
            }
        }
        noteMarks.forEachIndexed { i, mark ->
            val selected = picked[i]
            if (mark.needsPick || parts.count { it.label == mark.partLabel } != 1) {
                ChoiceRow(S("reason.needs_pick"), parts.map { it.part_id to it.label },
                    selected = selected, onSelect = { picked = picked + (i to it) })
            }
            TickLine(mark.mark.text, selected != null, "rw-typed-mark-$i") { keep ->
                if (!keep) picked = picked - i
                else parts.singleOrNull { it.label == mark.partLabel }?.let { picked = picked + (i to it.part_id) }
            }
        }
    }
    val canSave = if (skip) why.isNotBlank() else n != null && n in minCount..maxCount
    RwButton(S("capture.confirm"), primary = true, enabled = !busy && canSave) {
        busy = true
        scope.launch {
            try {
                val newPhoto = photo
                val countValue = if (skip) previousCount ?: 0 else checkNotNull(n)
                val record = withContext(Dispatchers.IO) {
                    val photoId = if (skip) null else newPhoto?.jpeg?.let(core::saveEvidence)
                    if (!skip && newPhoto != null && photoId == null) return@withContext null
                    val marks = picked.mapNotNull { (i, partId) -> noteMarks.getOrNull(i)?.let { CapturedMark(partId, it.mark) } }
                    val outcome = core.confirm(id, phase, part.part_id, view,
                        ConfirmedObservation(if (skip) saved?.label_text.orEmpty() else label,
                            if (skip) why.trim() else note, countValue > 0, countValue),
                        if (skip) emptyList() else accepted, photoId, if (skip) null else proposal,
                        if (skip) emptyList() else marks, skipped = skip, observed = previous)
                    if (outcome == null && photoId != null) core.removeEvidence(photoId)
                    outcome
                }
                if (record == null) message = S("err.save") else advance()
            } finally {
                busy = false
            }
        }
    }
}
