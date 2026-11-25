package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import com.midknightltd.returnwitness.data.Core
import kotlinx.coroutines.launch

@Composable
fun ConflictSheetHost(core: Core) {
    val conflicts by core.conflicts.collectAsState()
    val ws by core.workspace.collectAsState()
    val key = conflicts.firstOrNull() ?: return
    val name = ws.record?.name.orEmpty()
    val scope = rememberCoroutineScope()
    val scroll = if (largeText()) {
        Modifier.heightIn(min = quarterScreenHeight()).verticalScroll(rememberScrollState())
    } else {
        Modifier
    }
    androidx.activity.compose.BackHandler { }
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Tokens.p.shade.copy(alpha = 0.4f))
            // Swallows taps so nothing behind the sheet can be pressed; it is not a control itself.
            .pointerInput(Unit) { detectTapGestures { } }
            .safeDrawingPadding(),
        contentAlignment = Alignment.BottomCenter,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .background(AppTheme.pal.background)
                .then(scroll)
                .padding(Tokens.edge)
                .testTag("conflict-sheet"),
            verticalArrangement = Arrangement.spacedBy(Tokens.gap),
        ) {
            SectionTitle(S("conflict.line"))
            if (name.isNotBlank()) Text(text = name, style = AppType.bodyBold, color = AppTheme.pal.text, modifier = Modifier.testTag("conflict-name"))
            ButtonRow { button ->
                ActionButton(text = S("conflict.mine"), primary = true, modifier = button.testTag("conflict-mine"),
                    onClick = { scope.launch { core.keepMine(key); core.syncNow() } })
                ActionButton(text = S("conflict.theirs"), primary = false, modifier = button.testTag("conflict-theirs"),
                    onClick = { scope.launch { core.takeCloud(key) } })
            }
        }
    }
}
