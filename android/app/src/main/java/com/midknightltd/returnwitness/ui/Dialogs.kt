package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog

/**
 * The one dialog of the app. Material's AlertDialog draws its own default box when no colours are given, and the app
 * sets no Material colour scheme, so the box came out cream under light text (Pixel 6 report, 19 Nov). Every dialog
 * goes through here, and DialogContrastTest fails on a direct AlertDialog call anywhere else in ui/.
 * With [scrollAtLargeText], above 1.3 times text the whole dialog scrolls, buttons included.
 */
@Composable
fun ThemedDialog(
    onDismissRequest: () -> Unit,
    confirmButton: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    dismissButton: (@Composable () -> Unit)? = null,
    title: (@Composable () -> Unit)? = null,
    text: (@Composable () -> Unit)? = null,
    scrollAtLargeText: Boolean = false,
) {
    if (scrollAtLargeText && LocalDensity.current.fontScale > 1.3f) {
        Dialog(onDismissRequest = onDismissRequest) {
            Surface(
                modifier = modifier.fillMaxWidth(),
                shape = RoundedCornerShape(28.dp),
                color = Tokens.p.surface,
                contentColor = Tokens.p.text,
            ) {
                // The whole dialog moves so its buttons cannot cover the pictures or text.
                Column(
                    Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(24.dp),
                    verticalArrangement = Arrangement.spacedBy(Tokens.gap),
                ) {
                    title?.invoke()
                    text?.invoke()
                    confirmButton()
                    dismissButton?.invoke()
                }
            }
        }
        return
    }
    AlertDialog(
        onDismissRequest = onDismissRequest,
        confirmButton = confirmButton,
        modifier = modifier,
        // Material sets the two buttons of a row 8 apart; every neighbour here is 12 apart or more.
        dismissButton = dismissButton?.let { button -> { Box(Modifier.padding(end = 4.dp)) { button() } } },
        title = title,
        text = text,
        containerColor = Tokens.p.surface,
        titleContentColor = Tokens.p.text,
        textContentColor = Tokens.p.text,
        iconContentColor = Tokens.p.text,
    )
}
