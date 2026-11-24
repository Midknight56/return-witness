package com.midknightltd.returnwitness.ui

import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.text
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.Modifier
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.Composable
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.ExperimentalTextApi
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.midknightltd.returnwitness.R

/** Sofia Sans for words and Sofia Sans Condensed for titles and buttons (the redesign of 24 Nov 2026); both are variable fonts. */
@OptIn(ExperimentalTextApi::class)
private fun sofia(res: Int, weight: Int) = Font(res, FontWeight(weight), variationSettings = FontVariation.Settings(FontVariation.weight(weight)))

object Faces {
    val words: FontFamily = FontFamily(
        sofia(R.font.sofia_sans, 400), sofia(R.font.sofia_sans, 500), sofia(R.font.sofia_sans, 600), sofia(R.font.sofia_sans, 700),
    )
    val head: FontFamily = FontFamily(sofia(R.font.sofia_sans_condensed, 700), sofia(R.font.sofia_sans_condensed, 800))
    val mono: FontFamily = FontFamily.Monospace
}

object Type {
    val hero @Composable get() = TextStyle(fontFamily = Faces.head, fontWeight = FontWeight.ExtraBold, fontSize = 48.sp, lineHeight = 50.sp, color = Tokens.p.text)
    val title @Composable get() = TextStyle(fontFamily = Faces.head, fontWeight = FontWeight.ExtraBold, fontSize = 34.sp, lineHeight = 36.sp, color = Tokens.p.text)
    val heading @Composable get() = TextStyle(fontFamily = Faces.head, fontWeight = FontWeight.Bold, fontSize = 24.sp, lineHeight = 26.sp, color = Tokens.p.text)
    val body @Composable get() = TextStyle(fontFamily = Faces.words, fontWeight = FontWeight.Normal, fontSize = 17.sp, lineHeight = 24.sp, color = Tokens.p.text)
    val bodyBold @Composable get() = TextStyle(fontFamily = Faces.words, fontWeight = FontWeight.SemiBold, fontSize = 17.sp, lineHeight = 24.sp, color = Tokens.p.text)
    val small @Composable get() = TextStyle(fontFamily = Faces.words, fontWeight = FontWeight.Normal, fontSize = 14.sp, lineHeight = 20.sp, color = Tokens.p.secondText)
    val smallBold @Composable get() = TextStyle(fontFamily = Faces.words, fontWeight = FontWeight.Bold, fontSize = 14.sp, lineHeight = 20.sp, color = Tokens.p.secondText)
    val button get() = TextStyle(fontFamily = Faces.head, fontWeight = FontWeight.Bold, fontSize = 19.sp, lineHeight = 21.sp, letterSpacing = 0.03.em)
    val money @Composable get() = TextStyle(fontFamily = Faces.mono, fontWeight = FontWeight.Medium, fontSize = 17.sp, lineHeight = 22.sp, color = Tokens.p.text)
    val moneyLarge @Composable get() = TextStyle(fontFamily = Faces.mono, fontWeight = FontWeight.Bold, fontSize = 24.sp, lineHeight = 30.sp, color = Tokens.p.text)
}

/** The app's look from its boards: Tokens values, given through LocalLook so a test can try the other look. */
data class Look(val capitals: Boolean = Tokens.capitals, val raisedButtons: Boolean = Tokens.raisedButtons)

val LocalLook = staticCompositionLocalOf { Look() }

/** The words as drawn: in capitals when the look says so. */
@Composable
fun shown(words: String): String = if (LocalLook.current.capitals) words.uppercase() else words

/**
 * Only the drawn letters change: what a screen reader and a test read stays as the words are written. Put this on a
 * Text that draws `shown(words)`.
 */
fun Modifier.asWritten(words: String, asHeading: Boolean = false): Modifier = semantics {
    text = AnnotatedString(words)
    if (asHeading) heading()
}
