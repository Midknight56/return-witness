package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import com.midknightltd.returnwitness.data.Core
import com.midknightltd.returnwitness.data.createShop
import com.midknightltd.returnwitness.logic.codePointLength

@Composable
fun SetupScreen(core: Core, nav: NavState) {
    var name by rememberSaveable { mutableStateOf("") }
    var failed by rememberSaveable { mutableStateOf(false) }
    val clean = name.trim()
    ScreenFrame(title = S("shop_setup.title")) {
        Column(verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
            HintField(label = S("shop_setup.shop_name"), value = name, onValueChange = { name = it; failed = false }, placeholder = S.nameHint())
            FoamSlot(empty = false) {
                SectionTitle(S("shop_setup.starter_kit"))
                RwText(S("capture.object"))
                RwText(listOf(S("view.front"), S("view.back"), S("view.label")).joinToString(" · "))
            }
            if (failed) ErrorLine(S("setup.save_failed"))
            ActionButton(
                text = S("setup.start"),
                primary = true,
                enabled = clean.codePointLength() in 1..60,
                onClick = {
                    if (core.createShop(clean, S("shop_setup.starter_kit"), S("capture.object")) || core.workspace.value.record != null) {
                        nav.replace(Screen.Main(MainTab.Home))
                    } else failed = true
                },
            )
        }
    }
}
