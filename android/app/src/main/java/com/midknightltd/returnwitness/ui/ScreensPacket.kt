package com.midknightltd.returnwitness.ui

import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.graphics.RectF
import android.graphics.pdf.PdfDocument
import android.net.Uri
import android.provider.OpenableColumns
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.FileProvider
import com.midknightltd.hybridkit.gate.GateState
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.logic.*
import java.io.File
import java.io.OutputStream
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
internal fun PacketScreen(core: Core, nav: NavState, id: String) {
    val ws by core.workspace.collectAsState()
    val gate by core.gate.state.collectAsState()
    val online by core.env.signal.online.collectAsState()
    val deviceReady = gate is GateState.Ready
    val cloudReady = online && core.cloudOpen()
    val rental = ws.rentals().find { it.id == id }
    val kit = rental?.let { kitForRental(ws.allKits(), it) }
    val report = core.builtinPacket(id)
    val count = if (rental != null && kit != null) countReturn(kit, rental, ws.observations(id), ws.revisions(id)) else null
    val skipped = if (rental != null && kit != null) notCountedParts(kit, rental, ws.observations(id), ws.revisions(id)) else emptyList()
    val marks = ws.marks(id)
    val pairs = pairObservations(id, ws.observations(id))
    ObserveKitComparison(core, id)
    var draft by remember(id, report) { mutableStateOf<PacketSummary?>(null) }
    var typing by rememberSaveable(id) { mutableStateOf(false) }
    var closing by rememberSaveable(id) { mutableStateOf("") }
    var reason by remember { mutableStateOf("") }
    var message by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    var ready by remember { mutableStateOf<RestoreOut.Ready?>(null) }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val ink = Tokens.p.shade.toArgb()
    val summary = (draft?.body ?: report?.body)?.let {
        val note = closing.trim()
        if (note.isEmpty()) it else "$it\n$note"
    }

    fun export(out: OutputStream) {
        requireNotNull(summary)
        requireNotNull(rental)
        requireNotNull(kit)
        writePdf(out, core, kit, rental, summary, pairs,
            notCountedIds(ws.observations(id), ws.revisions(id)), ink)
    }

    fun runFile(work: suspend () -> Unit) {
        busy = true
        message = null
        scope.launch {
            try {
                work()
            } catch (cancel: kotlinx.coroutines.CancellationException) {
                throw cancel
            } catch (_: Exception) {
                message = S("export.failed")
            } finally {
                busy = false
            }
        }
    }

    fun writeSummary(cloud: Boolean) {
        if (busy || (if (cloud) !core.online || !core.cloudOpen() else !core.gate.isReady)) return
        val cloudOnly = !core.gate.isReady
        runFile {
            val read = core.writePacket(id, deviceOnly = !cloud, cloudOnly = cloudOnly)
            draft = read?.takeIf { it.source == "model" || !cloudOnly && core.gate.isReady }
            if (draft?.source == "model") { closing = ""; typing = false }
        }
    }

    fun shareFile() {
        runFile {
            val file = withContext(Dispatchers.IO) {
                val directory = File(context.cacheDir, "export").apply { mkdirs() }
                File.createTempFile("return-witness-", ".pdf", directory).also { target ->
                    try {
                        target.outputStream().use(::export)
                    } catch (error: Exception) {
                        target.delete()
                        throw error
                    }
                }
            }
            val uri = FileProvider.getUriForFile(context, "${context.packageName}.copies", file)
            val send = Intent(Intent.ACTION_SEND).apply {
                type = "application/pdf"
                putExtra(Intent.EXTRA_STREAM, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            context.startActivity(Intent.createChooser(send, null))
            core.telemetry.log("packet_export", mapOf("format" to "pdf"))
        }
    }

    val savePdf = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/pdf")) { uri ->
        if (uri != null) runFile {
            withContext(Dispatchers.IO) {
                checkNotNull(context.contentResolver.openOutputStream(uri)).use(::export)
            }
            core.telemetry.log("packet_export", mapOf("format" to "pdf"))
            message = S("export.ready")
        }
    }

    val saveCopy = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if (uri != null) runFile {
            withContext(Dispatchers.IO) {
                val bytes = core.copyArchive()
                checkNotNull(context.contentResolver.openOutputStream(uri)).use { it.write(bytes) }
            }
            core.telemetry.log("copy_save")
            message = S("export.ready")
        }
    }

    val openCopy = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) runFile {
            val result = withContext(Dispatchers.IO) { restoreRentalFile(core, context, uri) }
            when (result) {
                is RestoreOut.Ready -> ready = result
                RestoreOut.TooBig -> message = S("restore.too_big")
                RestoreOut.Bad -> message = S("restore.bad")
            }
        }
    }

    val pdfShare: (@Composable () -> Unit)? = if (rental == null || report == null || count == null) null else ({
        // The file steps are pinned: PDF beside Share, Share the one filled button unless closing the rental is the next step.
        val closing = rental.state == RentalState.BACK
        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap), verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
            val fs = androidx.compose.ui.platform.LocalDensity.current.fontScale
            ActionButton(S("packet.pdf"), false, Modifier.weight(1f).widthIn(min = (110 * fs).dp), enabled = !busy, icon = "picture_as_pdf") { savePdf.launch("return-witness-${core.today()}.pdf") }
            ActionButton(S("packet.share"), !closing, Modifier.weight(2f).widthIn(min = (140 * fs).dp), enabled = !busy, icon = "ios_share") { shareFile() }
        }
    })

    ScreenFrame(title = S("packet.title"), onBack = { nav.systemBack() }, bottom = pdfShare) {
        if (rental == null || report == null || count == null) {
            RwText(S("desk.empty"))
            return@ScreenFrame
        }
        RwCard {
            RwLabel(S("packet.preview"))
            val written = draft?.takeIf { it.source == "model" }
            RwText(requireNotNull(summary))
            AnswerChip(written?.side)
            if (deviceReady && draft?.reason != null) RwText(S("reason.${draft?.reason}"))
            if (busy) RwText(S("common.reading"))
            RwLabel(S("packet.write_summary"))
            Column(verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                ReadModelCard(core, gate, busy, onType = { draft = null; typing = true },
                    onCloud = { writeSummary(cloud = true) })
                if (deviceReady) {
                    RwButton(S("packet.on_device"), enabled = !busy, icon = "edit_note") { writeSummary(cloud = false) }
                    if (cloudReady) RwButton(S("packet.in_cloud"), enabled = !busy) { writeSummary(cloud = true) }
                }
                if (typing) RwField(S("packet.closing_note"), closing) {
                    closing = it.take(ReturnRules.returnLimit("confirmed_note_max"))
                }
            }
        }
        if (count.missing.isNotEmpty() || skipped.isNotEmpty() || marks.any { it.status == MarkStatus.unsure }) {
            RwLabel(S("packet.unresolved"))
            count.missing.forEach {
                RwSlot(empty = true) {
                    RwHead(it.label)
                    MissingChip(S("missing.line", "n" to it.missing))
                }
            }
            skipped.forEach { RwCard { RwText(skippedLine(it.label, it.phase.name.lowercase())) } }
            marks.filter { it.status == MarkStatus.unsure }.forEach {
                RwCard {
                    RwLabel(markStatusWords(it.status))
                    NoteChip(it.text)
                }
            }
        }
        rental.close_reason?.let { AdaptiveTableRow(S("packet.close_reason"), it) }
        if (rental.state == RentalState.BACK) {
            if (!closeGuard(rental).ok) {
                RwText(S("reason.signatures_or_reason_required"))
                RwField(S("rental.close_reason"), reason) { reason = it.take(ReturnRules.returnLimit("close_reason_max")) }
            }
            RwButton(S("rental.close"), primary = true, enabled = !busy) {
                val closed = core.closeRental(id, reason)
                message = S("reason.${closed.reason}")
            }
        }
        RwText(S("packet.copy_contents"))
        ListCard {
            ListRow(S("packet.save_copy"), lead = "save", onClick = { saveCopy.launch(core.copyName()) }, enabled = !busy)
            ListRow(S("packet.open_copy"), lead = "folder_open", divider = true, onClick = { openCopy.launch(arrayOf("application/json", "application/octet-stream")) }, enabled = !busy)
        }
        message?.let { RwText(it) }
    }

    val copy = ready
    if (copy != null) ThemedDialog(
        onDismissRequest = { ready = null },
        title = { SectionTitle(S("packet.open_copy")) },
        text = { RwText(S("restore.ready", "date" to com.midknightltd.returnwitness.data.Format.date(copy.madeOn), "n" to copy.count)) },
        confirmButton = {
            QuietButton(S("restore.open"), onClick = {
                ready = null
                if (core.openOlderWorkspace(copy.name)) {
                    core.telemetry.log("copy_open")
                    nav.replace(Screen.Main(MainTab.Home))
                } else message = S("err.save")
            })
        },
        dismissButton = { QuietButton(S("restore.keep"), onClick = { ready = null }) },
        scrollAtLargeText = true,
    )
}

private fun restoreRentalFile(core: Core, context: Context, uri: Uri): RestoreOut {
    val resolver = context.contentResolver
    val size = resolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use {
        if (it.moveToFirst() && !it.isNull(0)) it.getLong(0) else -1
    } ?: -1
    return core.restoreCopy(size) { checkNotNull(resolver.openInputStream(uri)) }
}

private fun writePdf(
    out: OutputStream,
    core: Core,
    kit: Kit,
    rental: Rental,
    summary: String,
    pairs: List<ObservationPair>,
    skipped: Set<String>,
    ink: Int,
) {
    val document = PdfDocument()
    val paper = PacketPdf(document, ink)
    try {
        paper.line(S("packet.title"))
        paper.line(kit.name)
        paper.line(summary)
        rental.close_reason?.let { paper.line(S("packet.close_reason")); paper.line(it) }
        paper.line(S("pair.title"))
        for (pair in pairs) {
            val part = kit.parts.find { it.part_id == pair.part_id } ?: continue
            paper.line(part.label)
            paper.line(viewWords(pair.view))
            paper.pair(core, pair.out, pair.back, skipped)
        }
        paper.line(S("sign.title"))
        listOf(
            Triple(S("sign.out"), S("sign.staff"), rental.signature_out_staff),
            Triple(S("sign.out"), S("sign.renter"), rental.signature_out_renter),
            Triple(S("sign.back"), S("sign.staff"), rental.signature_back_staff),
            Triple(S("sign.back"), S("sign.renter"), rental.signature_back_renter),
        ).forEach { (phase, who, picture) ->
            paper.line("$phase · $who")
            if (picture != null) paper.picture(core.readEvidence(picture), 135)
            else {
                val signed = when (phase to who) {
                    S("sign.out") to S("sign.staff") -> rental.signed.out_staff
                    S("sign.out") to S("sign.renter") -> rental.signed.out_renter
                    S("sign.back") to S("sign.staff") -> rental.signed.back_staff
                    else -> rental.signed.back_renter
                }
                paper.line(signed?.let(Format::day) ?: S("sign.not_signed"))
            }
        }
        paper.finish()
        document.writeTo(out)
    } finally {
        paper.finish()
        document.close()
    }
}

private class PacketPdf(private val document: PdfDocument, ink: Int) {
    private val paint = TextPaint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply { color = ink; textSize = 12f }
    private val width = 612
    private val height = 792
    private val inset = 44
    private val lineWidth = width - 2 * inset
    private var number = 0
    private var page: PdfDocument.Page? = null
    private var y = inset

    private fun reserve(space: Int): android.graphics.Canvas {
        if (page == null || y + space > height - inset) {
            finish()
            page = document.startPage(PdfDocument.PageInfo.Builder(width, height, ++number).create())
            y = inset
        }
        return checkNotNull(page).canvas
    }

    private fun layout(text: String, columns: Int = 1) = StaticLayout.Builder.obtain(
        text, 0, text.length, paint, (lineWidth - if (columns == 2) 16 else 0) / columns,
    ).setAlignment(Layout.Alignment.ALIGN_NORMAL).setIncludePad(false).build()

    fun line(text: String) {
        val layout = layout(text)
        for (i in 0 until layout.lineCount) {
            val top = layout.getLineTop(i)
            val bottom = layout.getLineBottom(i)
            val canvas = reserve(bottom - top)
            canvas.save()
            canvas.clipRect(inset, y, width - inset, y + bottom - top)
            canvas.translate(inset.toFloat(), (y - top).toFloat())
            layout.draw(canvas)
            canvas.restore()
            y += bottom - top
        }
        y += 9
    }

    private fun drawPicture(canvas: android.graphics.Canvas, bytes: ByteArray?, left: Int, span: Int, room: Int) {
        val bitmap = bytes?.let { BitmapFactory.decodeByteArray(it, 0, it.size) } ?: return
        val scale = minOf(span.toFloat() / bitmap.width, room.toFloat() / bitmap.height)
        try {
            canvas.drawBitmap(bitmap, null, RectF(left.toFloat(), y.toFloat(),
                left + bitmap.width * scale, y + bitmap.height * scale), paint)
        } finally {
            bitmap.recycle()
        }
    }

    fun picture(bytes: ByteArray?, room: Int) {
        drawPicture(reserve(room), bytes, inset, lineWidth, room)
        y += room + 9
    }

    fun pair(core: Core, out: Observation?, back: Observation?, skipped: Set<String>) {
        val left = core.readEvidence(out?.photo_local_id)
        val right = core.readEvidence(back?.photo_local_id)
        val room = if (left != null || right != null) 152 else 0
        val span = (lineWidth - 16) / 2
        val titles = listOf(
            layout(if (out == null) S("pair.no_out") else S("pair.out"), 2),
            layout(if (back == null) S("pair.no_back") else S("pair.back"), 2),
        )
        val titleHeight = titles.maxOf { it.height }
        val notes = listOf(out, back).map { row ->
            val fields = row?.confirmed
            val text = listOfNotNull(fields?.label_text, fields?.note,
                fields?.let { S(if (row.id in skipped) "capture.skipped" else if (it.present) "capture.present" else "capture.absent") })
                .filter { it.isNotBlank() }.joinToString("\n")
            layout(text, 2)
        }
        val canvas = reserve(titleHeight + room + 18)
        titles.forEachIndexed { i, text ->
            canvas.save()
            canvas.translate((inset + i * (span + 16)).toFloat(), y.toFloat())
            text.draw(canvas)
            canvas.restore()
        }
        y += titleHeight + 6
        if (room != 0) {
            drawPicture(canvas, left, inset, span, room)
            drawPicture(canvas, right, inset + span + 16, span, room)
            y += room + 6
        }
        for (line in 0 until notes.maxOf { it.lineCount }) {
            val lineHeight = notes.filter { line < it.lineCount }.maxOf { it.getLineBottom(line) - it.getLineTop(line) }
            val page = reserve(lineHeight)
            notes.forEachIndexed { i, text ->
                if (line >= text.lineCount) return@forEachIndexed
                val x = inset + i * (span + 16)
                val top = text.getLineTop(line)
                page.save()
                page.clipRect(x, y, x + span, y + text.getLineBottom(line) - top)
                page.translate(x.toFloat(), (y - top).toFloat())
                text.draw(page)
                page.restore()
            }
            y += lineHeight
        }
        y += 9
    }

    fun finish() {
        page?.let(document::finishPage)
        page = null
    }
}
