package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import com.midknightltd.returnwitness.data.Core
import com.midknightltd.returnwitness.data.latestKits

@Composable
internal fun KitsScreen(core: Core, nav: NavState) {
    val ws by core.workspace.collectAsState()
    ScreenFrame(title = S("kits.title"), onBack = { nav.systemBack() }) {
        RwButton(S("kits.new"), primary = true) { nav.to(Screen.KitEditor()) }
        val kits = ws.latestKits()
        if (kits.isEmpty()) RwText(S("kits.empty"))
        kits.forEach { kit ->
            RwRecordRow(kit.name, S("workspace.records", "n" to kit.parts.size)) {
                nav.to(Screen.KitEditor(kit.id))
            }
        }
    }
}

@Composable
internal fun RwRecordRow(title: String, supporting: String, onClick: () -> Unit) {
    CardBox(modifier = Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick)) {
        Column(Modifier.heightIn(min = Tokens.touch), verticalArrangement = Arrangement.Center) {
            SectionTitle(title)
            if (supporting.isNotBlank()) RwText(supporting)
        }
    }
}
