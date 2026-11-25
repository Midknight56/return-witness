package com.midknightltd.returnwitness.ui

import android.graphics.Bitmap
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.logic.Phase
import com.midknightltd.returnwitness.logic.RentalState
import java.io.ByteArrayOutputStream
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
internal fun SignOffScreen(core: Core, nav: NavState, id: String, phase: Phase) {
    val ws by core.workspace.collectAsState()
    val r = ws.rentals().find { it.id == id }
    val title = S(if (phase == Phase.OUT) "sign.out" else "sign.back")
    var drawing by remember { mutableStateOf<Boolean?>(null) }
    var failed by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    ScreenFrame(title = title, onBack = { nav.systemBack() }) {
        if (r == null) {
            RwText(S("desk.empty"))
            return@ScreenFrame
        }
        val staff = if (phase == Phase.OUT) r.signed.out_staff else r.signed.back_staff
        val renter = if (phase == Phase.OUT) r.signed.out_renter else r.signed.back_renter
        val staffPicture = if (phase == Phase.OUT) r.signature_out_staff else r.signature_back_staff
        val renterPicture = if (phase == Phase.OUT) r.signature_out_renter else r.signature_back_renter
        val both = staff != null && renter != null
        SectionTitle(S(when {
            both -> "sign.both_signed"
            staff != null || renter != null -> "sign.one_signed"
            else -> "sign.not_signed"
        }))
        if (drawing != null) {
            val isStaff = drawing == true
            SectionTitle(S(if (isStaff) "sign.staff" else "sign.renter"))
            key(isStaff) {
                SignaturePad(saving) { bytes ->
                    saving = true
                    scope.launch {
                        try {
                            failed = !withContext(Dispatchers.IO) { core.sign(id, phase, isStaff, bytes) }
                            if (!failed) drawing = null
                        } finally {
                            saving = false
                        }
                    }
                }
            }
            RwButton(S("common.cancel"), enabled = !saving) { drawing = null; failed = false }
        } else {
            val editable = r.state != RentalState.CLOSED
            SignatureRow(core, S("sign.staff"), staff, staffPicture, editable) { drawing = true }
            SignatureRow(core, S("sign.renter"), renter, renterPicture, editable) { drawing = false }
            RwButton(S("common.done"), primary = true) {
                nav.advance(if (phase == Phase.BACK) Screen.Packet(id) else Screen.RentalDesk(id))
            }
        }
        if (failed) ErrorLine(S("err.save"))
    }
}

@Composable
private fun SignatureRow(core: Core, title: String, signed: String?, image: String?, editable: Boolean, draw: () -> Unit) {
    CardBox {
        Column(verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
            AdaptiveTableRow(title, signed?.let(Format::date) ?: S("sign.not_signed"), keepValueWhole = signed != null)
            StoredPicture(core, image, title)
            if (editable) RwButton(S("sign.draw"), onClick = draw)
        }
    }
}

@Composable
private fun SignaturePad(saving: Boolean, onDone: (ByteArray) -> Unit) {
    val strokes = remember { mutableStateListOf<List<Offset>>() }
    val ink = Tokens.p.text
    val paper = Tokens.p.surface
    val label = S("sign.draw")
    Canvas(Modifier.fillMaxWidth().height(180.dp).background(paper).border(Tokens.hairline, Tokens.p.line)
        .semantics { contentDescription = label }
        .pointerInput(saving) {
            if (saving) return@pointerInput
            fun Offset.normalized() = Offset((x / size.width).coerceIn(0f, 1f), (y / size.height).coerceIn(0f, 1f))
            detectDragGestures(
                onDragStart = { strokes.add(listOf(it.normalized())) },
                onDrag = { change, _ ->
                    change.consume()
                    if (strokes.isNotEmpty()) strokes[strokes.lastIndex] = strokes.last() + change.position.normalized()
                },
            )
        }) {
        for (stroke in strokes) stroke.zipWithNext().forEach { (a, b) ->
            drawLine(ink, Offset(a.x * size.width, a.y * size.height),
                Offset(b.x * size.width, b.y * size.height), strokeWidth = 3.dp.toPx(), cap = StrokeCap.Round)
        }
    }
    RwButton(S("sign.clear"), enabled = strokes.isNotEmpty() && !saving) { strokes.clear() }
    RwButton(S("sign.done"), primary = true, enabled = strokes.any { it.size > 1 } && !saving) {
        onDone(signatureBytes(strokes, ink.toArgb(), paper.toArgb()))
    }
}

private fun signatureBytes(strokes: List<List<Offset>>, ink: Int, paper: Int): ByteArray {
    val bitmap = Bitmap.createBitmap(800, 300, Bitmap.Config.ARGB_8888)
    val canvas = android.graphics.Canvas(bitmap)
    canvas.drawColor(paper)
    val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
        color = ink
        strokeWidth = 5f
        strokeCap = android.graphics.Paint.Cap.ROUND
    }
    for (stroke in strokes) stroke.zipWithNext().forEach { (a, b) ->
        canvas.drawLine(a.x * bitmap.width, a.y * bitmap.height, b.x * bitmap.width, b.y * bitmap.height, paint)
    }
    return ByteArrayOutputStream().use { out ->
        try {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            out.toByteArray()
        } finally {
            bitmap.recycle()
        }
    }
}
