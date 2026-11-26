package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.midknightltd.hybridkit.gate.GateState
import com.midknightltd.returnwitness.data.Core
import com.midknightltd.returnwitness.data.cloudOpen
import kotlinx.coroutines.launch

/** The S20 sentence for a gate state (spec A 11); the card below gives it as the reason. */
fun gateLine(g: GateState): String = when (g) {
    GateState.Checking -> S("common.reading")
    GateState.Missing -> S("gate.phone_none")
    is GateState.CanDownload -> S("gate.downloadable")
    is GateState.Downloading -> S("gate.downloading", "pct" to downloadPct(g))
    is GateState.Ready -> S("gate.available")
    is GateState.DownloadFailed -> S("gate.error")
}

fun downloadPct(g: GateState.Downloading): Long = g.bytesTotal?.takeIf { it > 0 }?.let { g.bytesDownloaded * 100 / it } ?: 0

/** Spec A 3a, line 128: while the model downloads, a slim bar under the top bar; capture stays usable by hand. */
@Composable
fun ModelBar(gate: GateState) {
    if (gate !is GateState.Downloading) return
    Text(
        text = S("gate.bar", "pct" to downloadPct(gate)),
        style = Type.small,
        color = Tokens.p.text,
        modifier = Modifier.fillMaxWidth().background(Tokens.p.surface).padding(horizontal = Tokens.edge, vertical = 6.dp).testTag("model-bar"),
    )
}

@Composable
fun ModelMissingCard(
    gate: GateState, cloud: Boolean, onType: () -> Unit, onCloud: () -> Unit,
    onGet: (() -> Unit)? = null, busy: Boolean = false,
) {
    if (gate is GateState.Ready || gate is GateState.Checking) return
    CardBox(modifier = Modifier.fillMaxWidth().testTag("model-missing")) {
        Column(verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
            Text(text = S("gate.not_ready"), style = Type.bodyBold, color = Tokens.p.text)
            Text(text = gateLine(gate), style = Type.small, color = Tokens.p.secondText)
            // Stacked: a button fills its row, so two on one row left Use the cloud with no width.
            ActionButton(text = S("gate.type_it"), kind = ActionKind.Second, onClick = onType,
                enabled = !busy, modifier = Modifier.testTag("model-type"))
            if (cloud) ActionButton(text = S("gate.use_cloud"), kind = ActionKind.Second, onClick = onCloud,
                enabled = !busy, modifier = Modifier.testTag("model-cloud"))
            if (gate is GateState.CanDownload && onGet != null) {
                ActionButton(text = S("gate.get"), kind = ActionKind.Second, onClick = onGet,
                    modifier = Modifier.testTag("model-get"))
            }
        }
    }
}

internal suspend fun Core.getDeviceModel() {
    if (gate.state.value !is GateState.CanDownload) return
    telemetry.log("model_get_start", mapOf("platform" to "android"))
    val result = gate.download()
    telemetry.log("model_get_end", mapOf("platform" to "android", "ok" to if (result is GateState.Ready) "1" else "0"))
}

@Composable
internal fun ReadModelCard(
    core: Core, gate: GateState, busy: Boolean, onType: () -> Unit, onCloud: (() -> Unit)? = null,
) {
    val online by core.env.signal.online.collectAsState()
    val scope = rememberCoroutineScope()
    ModelMissingCard(gate, onCloud != null && online && core.cloudOpen(), onType,
        onCloud = { onCloud?.invoke() }, onGet = { scope.launch { core.getDeviceModel() } }, busy = busy)
}
