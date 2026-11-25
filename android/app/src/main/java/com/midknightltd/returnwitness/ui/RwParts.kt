package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp

// Parts of the "foam tray" redesign (24 Nov 2026). Lime means one thing: present, or the next step. A slot is cut into
// the foam; a missing part is a dashed magenta slot with its words. Words are never changed, only how they look.

/** The cut out slot: pale foam in light, darker than the background in dark (the web's rule). */
internal val Palette.foam: Color get() = if (dark) lerp(background, shade, 0.25f) else lerp(raised, shade, 0.015f)

/** Present: the slot fill and its words (lime on both grounds, the words charcoal). */
internal val Palette.slot: Color get() = if (dark) main else mainText
internal val Palette.slotText: Color get() = if (dark) mainText else main

/** A card: the surface with a hairline edge, no heavy outline. */
@Composable
internal fun RwCard(
    modifier: Modifier = Modifier,
    gap: Dp = Tokens.inner,
    content: @Composable ColumnScope.() -> Unit,
) {
    val shape = RoundedCornerShape(Tokens.corner)
    Column(
        modifier.fillMaxWidth().clip(shape).background(Tokens.p.surface).border(Tokens.hairline, Tokens.p.hair, shape).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(gap), content = content,
    )
}

/** A dashed outline on a rounded box, drawn behind the content. */
internal fun Modifier.dashedBox(color: Color, strokeWidth: Dp = 2.dp, corner: Dp = Tokens.corner): Modifier = drawBehind {
    val stroke = strokeWidth.toPx()
    drawRoundRect(
        color, topLeft = Offset(stroke / 2, stroke / 2), size = Size(size.width - stroke, size.height - stroke),
        cornerRadius = CornerRadius(corner.toPx()),
        style = Stroke(stroke, pathEffect = PathEffect.dashPathEffect(floatArrayOf(7.dp.toPx(), 6.dp.toPx()))),
    )
}

/** A slot cut into the foam. [empty] is a missing part: a dashed magenta edge on the background. */
@Composable
internal fun RwSlot(modifier: Modifier = Modifier, empty: Boolean = false, content: @Composable ColumnScope.() -> Unit) {
    val pal = Tokens.p
    val shape = RoundedCornerShape(Tokens.corner)
    val base = modifier.fillMaxWidth().clip(shape)
    val look = if (empty) base.background(pal.background).dashedBox(pal.error)
    else base.background(pal.foam).border(Tokens.hairline, pal.shade.copy(alpha = 0.25f), shape)
    Column(look.padding(Tokens.gap), verticalArrangement = Arrangement.spacedBy(Tokens.inner), content = content)
}

/** The tag after a heading (Front, Back): a small raised pill. */
@Composable
internal fun RwTag(text: String) {
    Box(Modifier.clip(RoundedCornerShape(14.dp)).background(Tokens.p.raised).padding(horizontal = 10.dp, vertical = 4.dp)) {
        Text(text, style = Type.smallBold, color = Tokens.p.text)
    }
}

/** A heading with its tag on the right; the tag drops under it when there is no room. */
@Composable
internal fun RwHead(title: String, tag: String? = null) {
    FlowRow(
        Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, itemVerticalAlignment = Alignment.CenterVertically,
        verticalArrangement = Arrangement.spacedBy(Tokens.inner),
    ) {
        Text(title, style = Type.heading, color = Tokens.p.text)
        if (tag != null) RwTag(tag)
    }
}

/** What a Present or Missing chip takes besides its words and its 16 sp icon: padding 7 and 10, the gap 5. */
internal val ChipExtra = 22.dp

/** Present 1: lime with a tick. */
@Composable
internal fun PresentChip(text: String) {
    val pal = Tokens.p
    Row(
        Modifier.clip(RoundedCornerShape(14.dp)).background(pal.slot).padding(start = 7.dp, end = 10.dp, top = 4.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        AppIcon("check", tint = pal.slotText, size = 16.sp)
        Text(text, style = Type.smallBold, color = pal.slotText, softWrap = false)
    }
}

/** Missing: a dashed magenta pill with its words and an icon. */
@Composable
internal fun MissingChip(text: String) {
    val pal = Tokens.p
    Row(
        Modifier.dashedBox(pal.error, 1.5.dp, 14.dp).padding(start = 7.dp, end = 10.dp, top = 4.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        AppIcon("error", tint = pal.error, size = 16.sp)
        Text(text, style = Type.smallBold, color = pal.error, softWrap = false)
    }
}

/** A note on a part (a mark): the waiting colours with a flag. */
@Composable
internal fun NoteChip(text: String) {
    val pal = Tokens.p
    Row(
        Modifier.clip(RoundedCornerShape(Tokens.inner)).background(pal.waiting).padding(horizontal = 8.dp, vertical = 6.dp),
        verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        AppIcon("flag", tint = pal.waitingText, size = 16.sp)
        Text(text, style = Type.smallBold, color = pal.waitingText)
    }
}

/** A step as words in capitals: Previous, Next, Skip. A 48 high target; off is underlined dashed-style, not faded. */
@Composable
internal fun StepLink(
    text: String, modifier: Modifier = Modifier, before: String? = null, after: String? = null,
    underline: Boolean = false, enabled: Boolean = true, onClick: () -> Unit,
) {
    val pal = Tokens.p
    val ink = if (enabled) pal.text else pal.secondText
    Row(
        modifier.heightIn(min = 48.dp).semantics(mergeDescendants = true) { role = Role.Button }
            .clickable(enabled = enabled, onClick = onClick).padding(horizontal = Tokens.inner, vertical = Tokens.inner),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        if (before != null) AppIcon(before, tint = ink)
        Text(
            text.uppercase(), style = Type.button, color = ink, modifier = Modifier.asWritten(text),
            textDecoration = if (underline || !enabled) TextDecoration.Underline else null,
        )
        if (after != null) AppIcon(after, tint = ink)
    }
}

/** A small outlined tool with an icon (Zoom): 44 high. */
@Composable
internal fun RwTool(text: String, icon: String, enabled: Boolean = true, onClick: () -> Unit) {
    val pal = Tokens.p
    val shape = RoundedCornerShape(Tokens.buttonCorner)
    val ink = if (enabled) pal.text else pal.secondOnRaised
    Row(
        Modifier.heightIn(min = 44.dp).clip(shape)
            .then(
                if (enabled) Modifier.border(Tokens.outline, pal.line, shape)
                else Modifier.background(pal.raised).dashedBox(pal.line, Tokens.outline, Tokens.buttonCorner),
            )
            .semantics(mergeDescendants = true) { role = Role.Button }.clickable(enabled = enabled, onClick = onClick)
            .padding(start = 8.dp, end = 12.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        AppIcon(icon, tint = ink)
        Text(text, style = Type.smallBold, color = ink)
    }
}

/** A small label in capitals over a group (Preview, Open items). */
@Composable
internal fun RwLabel(text: String) {
    Text(text.uppercase(), style = Type.smallBold.copy(letterSpacing = 0.05.em), color = Tokens.p.secondText, modifier = Modifier.asWritten(text, asHeading = true))
}
