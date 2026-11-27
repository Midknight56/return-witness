package com.midknightltd.returnwitness.data

import com.midknightltd.hybridkit.text.plainAnswer
import com.midknightltd.hybridkit.ai.Feature
import com.midknightltd.hybridkit.ai.flatSchemaText
import com.midknightltd.hybridkit.ai.KitPrompt
import com.midknightltd.hybridkit.ai.RunResult
import com.midknightltd.hybridkit.core.FailureKind
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.hybridkit.preview.PersonalDataLeak
import android.graphics.Bitmap
import com.midknightltd.hybridkit.preview.Attachment
import com.midknightltd.hybridkit.preview.DenyList
import com.midknightltd.hybridkit.queue.CloudJob
import com.midknightltd.hybridkit.queue.HandlerResult
import com.midknightltd.hybridkit.queue.JobStatus
import com.midknightltd.returnwitness.logic.*
import com.midknightltd.returnwitness.ui.S
import kotlinx.serialization.json.*

internal const val F1 = "f1_picture"
internal const val F2 = "f2_note_marks"
internal const val F3 = "f3_compare_part"
internal const val F4 = "f4_compare_kit"
internal const val F5 = "f5_packet"

// The shell's optional static extensions remain separate from features that need this Core's config.
val AppFeatures: List<Feature> = emptyList()

internal fun Core.registerReturnFeatures() {
    val light = { config.models("cloud_models_light") }
    val heavy = { config.models("cloud_models_heavy") }
    router.register(Feature(F1, Mode.PREFER_ON_DEVICE, light, answerSchema = answerSchema(F1), temperature = 0f, deviceAnswerTokens = 200, deviceSalvage = true))
    router.register(Feature(F2, Mode.PREFER_ON_DEVICE, light, answerSchema = answerSchema(F2), temperature = 0f, deviceAnswerTokens = 200, deviceSalvage = true))
    router.register(Feature(F3, Mode.PREFER_ON_DEVICE, light, answerSchema = answerSchema(F3), temperature = 0f, deviceAnswerTokens = 200, deviceSalvage = true))
    router.register(Feature(F4, Mode.ONLY_IN_CLOUD, light, answerSchema = answerSchema(F4)))
    router.register(Feature(F5, Mode.PREFER_IN_CLOUD, heavy, cloudTimeoutMs = 120_000,
        answerSchema = answerSchema(F5), deviceAnswerTokens = 256))
    queue.register(F4) { job, _ -> runKitJob(job) }
}

// The cloud schema form has no $ref: refs to ../domain_enums.json and sibling files are inlined here. A file set that
// cannot be flattened must not stop the app: the raw text goes on and the call runs without a cloud schema
// (CloudConfigTest proves the shipped files flatten).
private fun answerSchema(feature: String) =
    runCatching { flatSchemaText("ai/$feature.schema.json") { Shared.text("schemas/$it") } }
        .getOrElse { Shared.text("schemas/ai/$feature.schema.json") }
private val slot = Regex("""(?<!\{)\{([a-z_]+)\}(?!\})""")

private fun domainPrompt(feature: String, values: Map<String, String>, image: Bitmap? = null, size: Int = 0): KitPrompt {
    val file = if (feature == F3) "f3_compare" else feature
    val template = Shared.text("prompts/$file.txt")
    val text = slot.replace(template) { values.getValue(it.groupValues[1]) }.trim()
    return KitPrompt(text, image, size)
}

private data class FeatureAnswer(val shape: ReturnAnswerShape, val side: Side, val model: String?, val repaired: Boolean) {
    val data: JsonObject get() = shape.value
}

private fun Core.decodeAnswer(id: String, result: RunResult<String>): FeatureAnswer? {
    val reply = (result as? RunResult.Ok)?.reply ?: return null
    // The kit reads an answer in a code fence anywhere, and a bare list for a schema with one list field (F2 marks).
    val repair = reply.side == Side.DEVICE && router.feature(id).deviceSalvage
    val answer = readReturnAnswerShape(guard, "ai/$id.schema.json", reply.text, repair, returnReadGuard) ?: return null
    return FeatureAnswer(answer, reply.side, reply.cloudModel ?: reply.deviceModelName, repair)
}

private fun Core.safeCloudWords(text: String): Boolean {
    val values = workspace.value.rentals().flatMap { listOfNotNull(it.renter_name, it.renter_contact) }
    return DenyList(emptyList()).apply { setValues(values) }.findings(Payload("", text)).isEmpty()
}

private suspend fun Core.askBeforeCloud(id: String, prompt: KitPrompt, alwaysAsk: Boolean = false): Boolean {
    if (!cloudOpen() || !safeCloudWords(prompt.text)) return false
    val attachment = if (prompt.image != null) listOf(Attachment("image", prompt.imageBytes, S("capture.camera"))) else emptyList()
    val payload = Payload(id, prompt.text, attachment)
    return try {
        val decision = if (!alwaysAsk && attachment.isEmpty() && id in consent.textFeatures) {
            whatGoesUp.recordSent(payload)
            Decision.SEND
        } else whatGoesUp.ask(payload, alwaysAsk = true)
        decision == Decision.SEND && cloudOpen() && safeCloudWords(prompt.text)
    } catch (_: PersonalDataLeak) {
        false
    }
}

// A phone model given the raw schema text echoes the schema back instead of answering (Pixel, 25 Nov 2026). The phone
// gets one example answer instead, followed by the same schema and content checks when reading the reply.
private val deviceExamples = mapOf(
    // The example shows one list item so the phone's model sees the shape; it names no damage, and a device
    // answer's marks are dropped.
    F1 to """Example answer: {"object":"black camera body","label_text":"EOS 90D","marks":[{"text":"none","kind":"other"}]}""",
    F2 to """Answer with one JSON object and nothing else. Each mark has part_label, text copied from the note, and kind chosen from "scratch", "dent", "crack", "missing_piece", "dirt", "other". If the note names no marks, answer {"marks":[]}.
Example note: The tripod has a dent on the left leg.
Example part labels: ["Tripod"]
Example answer: {"marks":[{"part_label":"Tripod","text":"a dent on the left leg","kind":"dent"}]}
Now answer for the note above.""",
    F3 to """Answer with one JSON object and nothing else. Each change has a quote copied from the AFTER note and one kind from the list.
Example BEFORE: clean, no marks. Example AFTER: a new dent on the lid.
Example answer: {"same":false,"changes":[{"quote":"a new dent on the lid","kind":"dent"}]}
Now answer for the notes above.""",
    F5 to """Example answer: {"body":"Thank you for renting with us."}""",
)

internal fun devicePrompt(id: String, prompt: KitPrompt): KitPrompt =
    prompt.plus(deviceExamples.getValue(id))

private suspend fun Core.deviceAnswer(id: String, prompt: KitPrompt): FeatureAnswer? =
    decodeAnswer(id, router.text(id, devicePrompt(id, prompt), Side.DEVICE))

private fun FeatureAnswer.source(): com.midknightltd.returnwitness.logic.Side =
    when (side) {
        Side.DEVICE -> com.midknightltd.returnwitness.logic.Side.DEVICE
        Side.CLOUD -> com.midknightltd.returnwitness.logic.Side.CLOUD
        else -> com.midknightltd.returnwitness.logic.Side.TYPED
    }

internal data class PictureProposal(
    val value: ProposedObservation,
    val side: com.midknightltd.returnwitness.logic.Side,
    val model: String?,
    val notices: List<String> = emptyList(),
    val blankLabel: Boolean = false,
) {
    val hasProposal: Boolean get() = value.`object`.isNotBlank() || value.label_text.isNotBlank() ||
        value.marks.any { it.text.isNotBlank() }
}

internal suspend fun Core.pictureProposal(label: String, image: Bitmap?, size: Int): PictureProposal? {
    if (image == null || size <= 0) return null
    val id = F1
    val prompt = domainPrompt(id, emptyMap(), image, size).plus(JsonPrimitive(label).toString())
    fun checked(answer: FeatureAnswer?): PictureProposal? {
        if (answer == null) return null
        val fields = if (answer.repaired && answer.data["object"].strictText()?.let(::pictureDescriptionFits) == false)
            JsonObject(answer.data + ("object" to JsonNull)) else answer.data
        val checked = if (answer.repaired) {
            val defaults = mapOf("object" to JsonPrimitive(""), "label_text" to JsonPrimitive(""), "marks" to JsonArray(emptyList()))
            JsonObject(fields.mapValues { (key, value) -> if (value == JsonNull) defaults.getValue(key) else value })
        } else fields
        val data = checkF1(checked)?.get("proposal") ?: return null
        // The model's words as plain text: no markdown marks reach the form.
        val proposal = StoreJson.decodeFromJsonElement<ProposedObservation>(data).let { read ->
            read.copy(`object` = plainAnswer(read.`object`), label_text = plainAnswer(read.label_text),
                marks = if (answer.side == Side.CLOUD) read.marks.map { it.copy(text = plainAnswer(it.text)) }
                    else emptyList())
        }
        val notices = answer.shape.copy(value = fields).notices("marks")
        return PictureProposal(proposal, answer.source(), answer.model, notices, fields["label_text"] == JsonNull)
            .takeIf { it.hasProposal || notices.isNotEmpty() }
    }
    val device = domainPrompt("f1_device_picture", emptyMap(), image, size)
    checked(deviceAnswer(id, device))?.let { return it }
    if (!online || !askBeforeCloud(id, prompt, alwaysAsk = true) || !online) return null
    return checked(decodeAnswer(id, router.text(F1, prompt, Side.CLOUD)))
}

internal data class NoteMark(val partLabel: String, val mark: ProposedMark, val needsPick: Boolean,
    val side: com.midknightltd.returnwitness.logic.Side = com.midknightltd.returnwitness.logic.Side.TYPED)

internal suspend fun Core.noteMarks(
    note: String, labels: List<String>, onScreenLabel: String? = null, report: (List<String>) -> Unit = {},
): List<NoteMark> {
    if (note.isBlank()) return emptyList()
    val prompt = domainPrompt(F2, mapOf("note" to note, "part_labels" to JsonArray(labels.map(::JsonPrimitive)).toString()))
    val answer = deviceAnswer(F2, prompt) ?: return emptyList()
    val input = if (answer.repaired && answer.data["marks"] == JsonNull)
        buildJsonObject { put("marks", JsonArray(emptyList())) } else answer.data
    val marks = checkF2(input, note, labels, device = answer.side == Side.DEVICE, onScreenLabel = onScreenLabel)
        ?.getValue("marks")?.jsonArray
        ?: return emptyList()
    if (answer.repaired) {
        report(answer.noticesFor("marks", "text", marks.map { it.jsonObject.getValue("text") }.toSet()) { name ->
            name.strictText()?.let { isNoDamageNoteQuote(note, it) } == true
        })
    }
    return marks.map { row ->
        val entry = row.jsonObject
        NoteMark(entry.getValue("part_label").jsonPrimitive.content,
            ProposedMark(entry.getValue("text").jsonPrimitive.content, entry.readKind()),
            entry.getValue("needs_pick").jsonPrimitive.boolean, answer.source())
    }
}

private fun FeatureAnswer.noticesFor(
    list: String, key: String, kept: Set<JsonElement>, ignore: (JsonElement?) -> Boolean = { false },
): List<String> = buildList {
    val leftOut = shape.leftOut.filterNot { ignore((it.raw as? JsonObject)?.get(key)) }
    addAll(shape.copy(leftOut = leftOut).notices(list))
    // A row the app's own check drops is named only when the answer also needed repair.
    if (shape.leftOut.isEmpty() && data.values.none { it == JsonNull }) return@buildList
    (data[list] as? JsonArray)?.forEachIndexed { index, row ->
        val name = row.jsonObject[key]
        if (!ignore(name) && name !in kept) add(leftOutNotice(name, index))
    }
}

internal data class ComparedMark(val observation: Observation, val mark: ProposedMark)

private fun JsonObject.readKind(): MarkKind = StoreJson.decodeFromJsonElement(getValue("kind"))

private fun JsonObject.compared(observations: List<Observation>): List<ComparedMark> =
    getValue("changes").jsonArray.mapNotNull { row ->
        val change = row.jsonObject
        val quote = change.getValue("quote").jsonPrimitive.content
        val observation = observations.find { quote in it.confirmed?.note.orEmpty() } ?: return@mapNotNull null
        if (quote.codePointLength() > ReturnRules.aiLimit("mark_text_max_length")) return@mapNotNull null
        ComparedMark(observation, ProposedMark(quote, change.readKind()))
    }

internal suspend fun Core.comparePart(id: String, pair: ObservationPair,
    report: (List<String>) -> Unit = {},
    answered: (com.midknightltd.returnwitness.logic.Side) -> Unit = {}): Boolean {
    val back = pair.back ?: return false
    // A skipped view's note is why it was skipped, not a note about the part.
    val counted = countedRows(listOfNotNull(pair.out, back), workspace.value.revisions(id))
    val note = back.confirmed?.note.orEmpty()
    if (back !in counted || note.isBlank()) return false
    val out = pair.out?.takeIf { it in counted }?.confirmed?.note.orEmpty()
    val prompt = domainPrompt(F3, mapOf("out" to out, "back" to note))
    val answer = deviceAnswer(F3, prompt)
    val data = answer?.data
    val input = if (answer?.repaired == true && data != null) buildJsonObject {
        put("same", data["same"]?.takeUnless { it == JsonNull } ?: JsonPrimitive(false))
        put("changes", data["changes"] as? JsonArray ?: JsonArray(emptyList()))
    } else data
    val checked = checkF3(input, note, out, device = answer?.side == Side.DEVICE)
    val suggestions = checked?.compared(listOf(back)).orEmpty()
    if (answer?.repaired == true && checked != null) {
        report(answer.noticesFor("changes", "quote", suggestions.map { JsonPrimitive(it.mark.text) }.toSet()))
    }
    if (checked != null) answer?.let { answered(it.source()) }
    telemetry.log("compare", mapOf("kind" to "part", "side" to if (checked != null) "device" else "typed"))
    return checked != null && addComparisonMarks(id, suggestions)
}

private val noComparisons = buildJsonObject { put("parts", JsonArray(emptyList())) }

private data class KitComparison(
    val workspaceId: String,
    val parts: List<PartNotes>,
    val back: List<Observation>,
) {
    fun prompt(): KitPrompt {
        val body = cloudBody("F4", buildJsonObject { put("parts", StoreJson.encodeToJsonElement(parts)) })
        return domainPrompt(F4, mapOf("parts" to body.getValue("parts").toString()))
    }
}

private fun Core.kitComparison(id: String): KitComparison? {
    val snapshot = workspace.value
    val workspaceId = snapshot.record?.id ?: return null
    val rental = snapshot.rentals().find { it.id == id && it.state != RentalState.CLOSED } ?: return null
    val kit = kitForRental(snapshot.allKits(), rental) ?: return null
    val observations = pairObservations(id, countedRows(snapshot.observations(id), snapshot.revisions(id)))
    val parts = kit.parts.map { part ->
        val pairs = observations.filter { it.part_id == part.part_id }
        PartNotes(part.part_id, pairs.mapNotNull { it.out?.confirmed?.note?.takeIf(String::isNotBlank) },
            pairs.mapNotNull { it.back?.confirmed?.note?.takeIf(String::isNotBlank) })
    }
    return KitComparison(workspaceId, parts, observations.mapNotNull { it.back })
}

internal suspend fun Core.compareKit(id: String): String? {
    val comparison = kitComparison(id) ?: return null
    val prompt = comparison.prompt()
    if (!askBeforeCloud(F4, prompt)) return null
    if (kitComparison(id) != comparison) return null
    if (online) {
        when (val outcome = runKitComparison(comparison, prompt)) {
            is HandlerResult.Done -> {
                val result = outcome.result ?: return null
                if (kitComparison(id) != comparison || !applyKitResult(id, comparison, result)) return null
                return id
            }
            is HandlerResult.Fail -> return null
            is HandlerResult.Retry -> if (outcome.failure.kind != FailureKind.OFFLINE) return null
        }
    }
    return queue.enqueue(F4, payload = prompt.text, payloadRef = comparison.workspaceId, target = id, approved = true).id
}

private suspend fun Core.runKitJob(job: CloudJob): HandlerResult {
    if (!job.approved) return HandlerResult.Fail("kit_compare_refused")
    if (!cloudOpen() || !online) return HandlerResult.Retry(
        com.midknightltd.hybridkit.core.KitFailure(FailureKind.OFFLINE, "Cloud closed"),
    )
    val id = job.target ?: return HandlerResult.Fail("kit_compare_refused")
    val comparison = kitComparison(id) ?: return HandlerResult.Fail("kit_compare_refused")
    val prompt = comparison.prompt()
    if (job.payloadRef != comparison.workspaceId || job.payload != prompt.text || !safeCloudWords(prompt.text))
        return HandlerResult.Fail("kit_compare_refused")
    return runKitComparison(comparison, prompt)
}

private suspend fun Core.runKitComparison(comparison: KitComparison, prompt: KitPrompt): HandlerResult {
    val result = router.text(F4, prompt, Side.CLOUD)
    if (result is RunResult.Failed) return HandlerResult.Retry(result.failure)
    val answer = decodeAnswer(F4, result) ?: return HandlerResult.Fail("kit_compare_refused")
    val checked = checkF4(answer.data, comparison.parts, noComparisons)
    telemetry.log("compare", mapOf("kind" to "kit", "side" to "cloud"))
    return HandlerResult.Done(checked.toString())
}

internal fun Core.applyKitComparison(job: CloudJob): Boolean {
    val id = job.target ?: return false
    val result = job.result ?: return false
    if (job.kind != F4 || job.status != JobStatus.DONE) return false
    val comparison = kitComparison(id) ?: return false
    if (job.payloadRef != comparison.workspaceId || job.payload != comparison.prompt().text) return false
    return applyKitResult(id, comparison, result)
}

private fun Core.applyKitResult(id: String, comparison: KitComparison, result: String): Boolean {
    val parts = (runCatching { StoreJson.parseToJsonElement(result) }.getOrNull() as? JsonObject)
        ?.get("parts") as? JsonArray ?: return false
    val suggestions = runCatching {
        parts.flatMap { raw ->
            val row = raw.jsonObject
            val part = row.getValue("part_id").jsonPrimitive.content
            row.compared(comparison.back.filter { it.part_id == part })
        }
    }.getOrNull() ?: return false
    return addComparisonMarks(id, suggestions)
}

private data class DraftInputs(val facts: JsonObject, val slots: JsonObject)

private fun Core.packetInputs(id: String): DraftInputs? {
    val snapshot = workspace.value
    val rental = snapshot.rentals().find { it.id == id } ?: return null
    val kit = kitForRental(snapshot.allKits(), rental) ?: return null
    val count = countReturn(kit, rental, snapshot.observations(id), snapshot.revisions(id))
    val facts = buildJsonObject {
        put("skipped", buildJsonArray {
            notCountedParts(kit, rental, snapshot.observations(id), snapshot.revisions(id)).forEach { part -> add(buildJsonObject {
                put("label", part.label)
                put("phase", part.phase.name.lowercase())
            }) }
        })
        put("counts", StoreJson.encodeToJsonElement(count.counts))
        put("missing", StoreJson.encodeToJsonElement(count.missing))
        put("marks", buildJsonArray {
            snapshot.marks(id).forEach { mark -> add(buildJsonObject {
                put("text", mark.text)
                put("status", mark.status.name)
            }) }
        })
    }
    val slots = buildJsonObject {
        put("SHOP", snapshot.shopSettings()?.shop_name ?: snapshot.record?.name.orEmpty())
        put("DATE", Format.day(rental.back_at ?: rental.out_at))
    }
    return DraftInputs(facts, slots)
}

internal fun Core.builtinPacket(id: String): PacketSummary? =
    packetInputs(id)?.let { checkF5(null, it.facts, it.slots) }

internal suspend fun Core.writePacket(id: String, deviceOnly: Boolean = false): PacketSummary? {
    val inputs = packetInputs(id) ?: return null
    val prompt = domainPrompt("f5_closing", emptyMap())
    val cloud = !deviceOnly && online && askBeforeCloud(F5, prompt)
    val model = if (cloud) {
        if (online) decodeAnswer(F5, router.text(F5, prompt, Side.CLOUD)) else null
    } else deviceAnswer(F5, prompt)
    if (packetInputs(id) != inputs) return null
    val summary = checkF5(model?.data, inputs.facts, inputs.slots)
    return if (summary.source == "model") summary.copy(side = model?.source()) else summary
}

const val MODEL_TEST = "model_test"

internal fun Core.registerModelTest() {
    router.register(Feature(MODEL_TEST, Mode.ONLY_ON_DEVICE, { config.models("cloud_models_light") }))
}

fun featureCode(id: String): String = id

fun Core.cloudOpen(): Boolean = config.cloudOn(cloudHelpPasses())

fun Core.grantText(feature: String) {
    savePrivate { private ->
        val consent = private.consent ?: Consent(updatedAt = now())
        private.copy(consent = consent.copy(textFeatures = (consent.textFeatures + feature).distinct(), updatedAt = now()))
    }
}

sealed interface TryOut {
    data class Answer(val text: String, val side: Side, val ms: Long) : TryOut
    data class Error(val kind: FailureKind) : TryOut
}

private fun RunResult<String>.toTryOut(): TryOut = when (this) {
    is RunResult.Ok -> TryOut.Answer(reply.text, reply.side, reply.ms)
    is RunResult.Failed -> TryOut.Error(failure.kind)
}

suspend fun Core.tryDevice(promptText: String): TryOut =
    router.text(MODEL_TEST, KitPrompt(promptText), Side.DEVICE).toTryOut()

suspend fun Core.tryCloud(promptText: String): TryOut? {
    if (!cloudOpen() || !online) return null
    val decision = try {
        whatGoesUp.ask(Payload(MODEL_TEST, promptText), alwaysAsk = true)
    } catch (_: PersonalDataLeak) {
        return null
    }
    if (decision != Decision.SEND || !cloudOpen() || !online) return null
    return router.text(MODEL_TEST, KitPrompt(promptText), Side.CLOUD).toTryOut()
}

fun Core.modelKeyOf(feature: String): String =
    if ((runCatching { router.feature(feature).cloudTimeoutMs }.getOrNull() ?: 0L) >= 120_000L)
        "cloud_models_heavy"
    else "cloud_models_light"
