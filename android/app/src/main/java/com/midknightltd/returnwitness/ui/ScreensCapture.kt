package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.material3.Text
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import androidx.compose.ui.Modifier
import com.midknightltd.hybridkit.gate.GateState
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.logic.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
internal fun CaptureScreen(core: Core, nav: NavState, id: String, phase: Phase, manualSlot: Pair<String, View>? = null) {
    val ws by core.workspace.collectAsState()
    val rental = ws.rentals().find { it.id == id }
    val kit = rental?.let { kitForRental(ws.allKits(), it) }
    val slots = kit?.parts.orEmpty().flatMap { part -> part.views.map { part to it } }
    var index by rememberSaveable(id, phase, manualSlot) {
        mutableIntStateOf(slots.indexOfFirst { (part, view) -> (part.part_id to view) == manualSlot }.coerceAtLeast(0))
    }
    val current = slots.getOrNull(index)
    val title = S(if (phase == Phase.OUT) "capture.out_title" else "capture.back_title")
    // Confirm is the one filled button: the part card below hands it up, and it sits pinned under the screen.
    var pinned by remember { mutableStateOf<(@Composable () -> Unit)?>(null) }
    ScreenFrame(title = title, onBack = { nav.systemBack() }, bottom = pinned, task = true) {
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
        // A skipped view that was not counted gives no count to the next view.
        val skipped = notCountedIds(rows, ws.revisions(id))
        val previousCount = rows.filter { it.phase == phase && it.part_id == part.part_id && it.confirmed != null && it.id !in skipped }
            .maxByOrNull { it.at }?.confirmed?.count
        RwCard(gap = Tokens.gap) {
            RwHead(part.label, viewWords(view))
            Text("${index + 1} / ${slots.size}", style = Type.small, color = Tokens.p.secondText)
            key(part.part_id, view) {
                CaptureView(core, id, phase, kit.parts, part, view, pair, previousCount, prior?.let(ws::skipReason).orEmpty(),
                    prior?.id in skipped, (part.part_id to view) == manualSlot, { pinned = it }) {
                    if (index < slots.lastIndex) index++
                    else if (phase == Phase.OUT) nav.advance(Screen.SignOff(id, phase))
                    else nav.advance(Screen.Pairs(id))
                }
            }
            FlowRow(
                Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween,
                verticalArrangement = Arrangement.spacedBy(Tokens.gap),
            ) {
                StepLink(S("pair.previous"), before = "chevron_left", enabled = index > 0) { index-- }
                StepLink(S("pair.next"), after = "chevron_right", enabled = prior != null) {
                    if (index < slots.lastIndex) index++
                    else if (phase == Phase.OUT) nav.advance(Screen.SignOff(id, phase))
                    else nav.advance(Screen.Pairs(id))
                }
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
    notCounted: Boolean,
    startTyping: Boolean,
    pin: ((@Composable () -> Unit)?) -> Unit,
    advance: () -> Unit,
) {
    val previous = if (phase == Phase.OUT) pair?.out else pair?.back
    // What was typed into a view before. A skipped view that was not counted holds nothing but its reason.
    val saved = previous?.confirmed?.takeUnless { notCounted }
    var label by rememberSaveable { mutableStateOf(saved?.label_text.orEmpty()) }
    var note by rememberSaveable { mutableStateOf(saved?.note.orEmpty()) }
    var count by rememberSaveable { mutableStateOf((saved?.count ?: previousCount ?: part.qty).toString()) }
    var skip by rememberSaveable { mutableStateOf(!startTyping && savedSkipReason.isNotEmpty()) }
    var why by rememberSaveable { mutableStateOf(savedSkipReason) }
    var typedMark by rememberSaveable { mutableStateOf("") }
    var typed by rememberSaveable { mutableStateOf(startTyping || saved != null) }
    var photo by remember { mutableStateOf<RentalPhoto?>(null) }
    var proposal by remember { mutableStateOf<PictureProposal?>(null) }
    var accepted by remember { mutableStateOf(emptyList<ProposedMark>()) }
    var noteMarks by remember { mutableStateOf(emptyList<NoteMark>()) }
    fun suggestedPart(mark: NoteMark): Part? = when {
        mark.needsPick -> null
        mark.partLabel == part.label -> part
        else -> parts.singleOrNull { it.label == mark.partLabel }
    }
    // Who answered the last picture reading or note search; nothing until a model has.
    var answerSide by remember { mutableStateOf<com.midknightltd.returnwitness.logic.Side?>(null) }
    var picked by remember { mutableStateOf(emptyMap<Int, String>()) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var notices by remember { mutableStateOf(emptyList<String>()) }
    val gate by core.gate.state.collectAsState()
    val online by core.env.signal.online.collectAsState()
    val deviceReady = gate is GateState.Ready
    val pictureUnavailable = !deviceReady && !(online && core.cloudOpen())
    val pictureRefused = S("reason.picture_refused")
    val noteRefused = S("reason.note_refused")
    fun typeNote() {
        typed = true
        skip = false
        message = S("capture.typed_path")
        notices = emptyList()
    }
    val scope = rememberCoroutineScope()
    val camera = rememberRentalCamera { result ->
        typed = true
        notices = emptyList()
        if (result == null) {
            message = pictureRefused
        } else {
            busy = true
            photo = result
            skip = false
            message = null
            answerSide = null
            scope.launch {
                try {
                    val read = core.pictureProposal(part.label, result.bitmap, result.jpeg.size)
                    if (read?.blankLabel == true && label == proposal?.value?.label_text) label = ""
                    notices = read?.notices.orEmpty()
                    proposal = read?.takeIf { it.hasProposal }
                    answerSide = proposal?.side
                    accepted = proposal?.value?.marks.orEmpty().filter { mark ->
                        mark.text.isNotBlank() && mark.text.none(Char::isDigit)
                    }
                    proposal?.value?.label_text?.takeIf {
                        it.isNotBlank() && (answerSide == Side.DEVICE || it.none(Char::isDigit))
                    }?.let { label = it }
                    message = when {
                        proposal != null -> S("capture.proposal_waiting")
                        notices.isEmpty() -> pictureRefused
                        else -> null
                    }
                } finally {
                    busy = false
                }
            }
        }
    }
    val fontScale = LocalDensity.current.fontScale
    if (phase == Phase.BACK) {
        FlowRow(
            Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap),
            verticalArrangement = Arrangement.spacedBy(Tokens.gap), maxItemsInEachRow = if (fontScale > 1.3f) 1 else 2,
        ) {
            RwSlot(Modifier.weight(1f)) {
                Text(S("capture.out_picture"), style = Type.smallBold, color = Tokens.p.secondText)
                StoredPicture(core, pair?.out?.photo_local_id, S("capture.out_picture"), S("capture.no_out_picture"))
            }
            RwSlot(Modifier.weight(1f)) {
                Text(S("pair.back"), style = Type.smallBold, color = Tokens.p.secondText)
                if (photo != null) Picture(photo!!.bitmap, S("pair.back")) else PhotoSlot()
            }
        }
    } else {
        photo?.let { Picture(it.bitmap, S("capture.out_picture")) }
    }
    if (photo == null && previous?.photo_local_id != null) {
        StoredPicture(core, previous.photo_local_id, S("capture.camera"))
    } else if (photo == null && phase == Phase.OUT) PhotoSlot()
    // Camera and Type are outlined (the filled button is Confirm, pinned); Skip is a link.
    FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap), verticalArrangement = Arrangement.spacedBy(Tokens.gap), itemVerticalAlignment = Alignment.CenterVertically) {
        ActionButton(S("capture.camera"), false, Modifier.weight(1f).widthIn(min = (90 * fontScale).dp), enabled = !busy, icon = "photo_camera", onClick = camera)
        ActionButton(S("capture.type"), false, Modifier.weight(1f).widthIn(min = (90 * fontScale).dp), enabled = !busy, icon = "keyboard", onClick = ::typeNote)
        StepLink(S("capture.skip"), underline = true, enabled = !busy) { skip = !skip; typed = true; message = null }
    }
    if (busy) RwText(S("common.reading"))
    if (pictureUnavailable) ReadModelCard(core, gate, busy, onType = ::typeNote)
    message?.takeUnless {
        (it == pictureRefused && pictureUnavailable) || (it == noteRefused && !deviceReady)
    }?.let { RwText(it) }
    ReadNotices(notices)
    if (previous?.confirmed != null) RwText(S(if (savedSkipReason.isEmpty()) "capture.confirmed" else "capture.skipped"))
    if (!typed) {
        // Confirm is there from the start, off until a part is typed (the board's pinned bar).
        PinConfirm(pin, enabled = false) {}
        return
    }

    val maxCount = ReturnRules.returnLimit("confirmed_count_max")
    val minCount = ReturnRules.returnLimit("confirmed_count_min")
    val n = count.toIntOrNull()
    if (skip) {
        RwField(S("capture.skip_reason"), why) { why = it.take(ReturnRules.returnLimit("confirmed_note_max")) }
    } else {
        proposal?.value?.`object`?.takeIf {
            it.isNotBlank() && (proposal?.side == Side.DEVICE || it.none(Char::isDigit))
        }?.let {
            AdaptiveTableRow(S("capture.object"), it)
        }
        AnswerChip(answerSide)
        ChoiceRow(S("capture.count"), (minCount..minOf(maxOf(1, part.qty), 6)).map {
            it to if (it == 0) S("capture.absent") else it.toString()
        }, selected = n, onSelect = { count = it.toString() })
        RwField(S("kit.quantity"), count) { count = it.filter(Char::isDigit).take(2) }
        RwField(S("capture.label_text"), label) { label = it.take(ReturnRules.returnLimit("confirmed_label_max")) }
        RwField(S("capture.note"), note) {
            note = it.take(ReturnRules.returnLimit("confirmed_note_max"))
            noteMarks = emptyList()
            picked = emptyMap()
            notices = emptyList()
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
        RwButton(S("up.feature_f2_note_marks"), enabled = !busy && note.isNotBlank()) {
            busy = true
            notices = emptyList()
            scope.launch {
                try {
                    val found = core.noteMarks(note, parts.map(Part::label), onScreenLabel = part.label) { notices = it }
                    noteMarks = found
                    found.firstOrNull()?.let { answerSide = it.side }
                    picked = found.mapIndexedNotNull { i, mark ->
                        suggestedPart(mark)?.let { i to it.part_id }
                    }.toMap()
                    message = noteRefused.takeIf { found.isEmpty() && notices.isEmpty() }
                } finally {
                    busy = false
                }
            }
        }
        if (!pictureUnavailable && !deviceReady && note.isNotBlank()) {
            ReadModelCard(core, gate, busy, onType = ::typeNote)
        }
        noteMarks.forEachIndexed { i, mark ->
            val selected = picked[i]
            val suggested = suggestedPart(mark)
            if (suggested == null) {
                ChoiceRow(S("reason.needs_pick"), parts.map { it.part_id to it.label },
                    selected = selected, onSelect = { picked = picked + (i to it) })
            }
            TickLine(mark.mark.text, selected != null, "rw-typed-mark-$i") { keep ->
                if (!keep) picked = picked - i
                else if (suggested != null) picked = picked + (i to suggested.part_id)
            }
        }
        // A mark typed by hand, as on web: it needs no model.
        RwField(S("capture.marks"), typedMark) { typedMark = it.take(ReturnRules.aiLimit("mark_text_max_length")) }
    }
    val canSave = if (skip) why.isNotBlank() else n != null && n in minCount..maxCount
    PinConfirm(pin, enabled = !busy && canSave) {
        busy = true
        scope.launch {
            try {
                val newPhoto = photo
                val countValue = if (skip) previousCount ?: 0 else checkNotNull(n)
                val record = withContext(Dispatchers.IO) {
                    val photoId = if (skip) null else newPhoto?.jpeg?.let(core::saveEvidence)
                    if (!skip && newPhoto != null && photoId == null) return@withContext null
                    val marks = picked.mapNotNull { (i, partId) -> noteMarks.getOrNull(i)?.let { CapturedMark(partId, it.mark) } } +
                        listOfNotNull(typedMark.trim().takeIf(String::isNotEmpty)?.let { CapturedMark(part.part_id, ProposedMark(it, MarkKind.OTHER)) })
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

/** Confirm is the screen's one filled button: it is handed up to the frame and pinned under the screen. */
@Composable
private fun PinConfirm(pin: ((@Composable () -> Unit)?) -> Unit, enabled: Boolean, onClick: () -> Unit) {
    val on = rememberUpdatedState(enabled)
    val click = rememberUpdatedState(onClick)
    DisposableEffect(Unit) {
        pin { RwButton(S("capture.confirm"), primary = true, enabled = on.value, icon = "check") { click.value() } }
        onDispose { pin(null) }
    }
}

/** The place a picture goes, before there is one: a foam slot with diagonal stripes. */
@Composable
private fun PhotoSlot() {
    val pal = Tokens.p
    val shape = androidx.compose.foundation.shape.RoundedCornerShape(Tokens.corner)
    androidx.compose.foundation.layout.Box(
        Modifier.fillMaxWidth().height(150.dp).clip(shape).background(pal.foam)
            .border(Tokens.hairline, pal.shade.copy(alpha = 0.25f), shape)
            .drawBehind {
                val step = 20.dp.toPx()
                var x = -size.height
                while (x < size.width) {
                    drawLine(pal.raised, androidx.compose.ui.geometry.Offset(x, size.height), androidx.compose.ui.geometry.Offset(x + size.height, 0f), strokeWidth = 10.dp.toPx())
                    x += step
                }
            },
    )
}
