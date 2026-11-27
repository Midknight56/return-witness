package com.midknightltd.returnwitness.logic

import java.text.Normalizer
import kotlinx.serialization.json.*

private val markKinds: Set<String>
    get() = Shared.json("schemas/domain_enums.json").getValue("\$defs").jsonObject
        .getValue("mark_kind").jsonObject.getValue("enum").jsonArray
        .map { it.jsonPrimitive.content }.toSet()

fun checkF1(answer: JsonElement?): JsonObject? {
    val proposal = answer.objectWithKeys("object", "label_text", "marks") ?: return null
    val description = proposal["object"].strictText() ?: return null
    val label = proposal["label_text"].strictText() ?: return null
    val marks = proposal["marks"] as? JsonArray ?: return null
    val rules = ReturnRules
    if (description.codePointLength() > rules.aiLimit("object_max_length") ||
        !pictureDescriptionFits(description) ||
        label.codePointLength() > rules.aiLimit("label_text_max_length") ||
        marks.size > rules.aiLimit("marks_max")
    ) return null

    val kinds = markKinds
    val textLimit = rules.aiLimit("proposed_mark_text_max_length")
    for (row in marks) {
        val mark = row.objectWithKeys("text", "kind") ?: return null
        val text = mark["text"].strictText() ?: return null
        if (text.codePointLength() > textLimit || mark["kind"].strictText() !in kinds) return null
    }
    return buildJsonObject {
        put("proposal", JsonObject(proposal + mapOf(
            "object" to JsonPrimitive(pictureText(description, label = false)),
            "label_text" to JsonPrimitive(pictureText(label, label = true)),
        )))
    }
}

internal fun pictureDescriptionFits(text: String): Boolean =
    returnWord.findAll(text).count() <= ReturnRules.aiLimit("object_max_words")

internal fun isNoDamageNoteQuote(note: String, quote: String): Boolean =
    exactQuote(note, quote, ReturnRules.aiLimit("mark_text_max_length")) && onlyNoDamageClauses(quote)

private fun checkedKind(kind: JsonElement, quote: String, device: Boolean): JsonElement {
    if (!device) return kind
    when (kind.jsonPrimitive.content) {
        "scratch" -> return if (namesScratch(quote)) kind else JsonPrimitive("other")
        "other" -> Unit
        else -> return kind
    }

    val damageKinds = contentWords(Normalizer.normalize(quote, Normalizer.Form.NFC)).mapNotNull { word ->
        when (word) {
            "dent", "dents", "dented" -> "dent"
            "crack", "cracks", "cracked" -> "crack"
            "missing" -> "missing_piece"
            "dirt", "dirty", "stain", "stained", "sand" -> "dirt"
            else -> if (namesScratch(word)) "scratch" else null
        }
    }
    return damageKinds.singleOrNull()?.let { JsonPrimitive(it) } ?: kind
}

private const val LEADING_AND = "and "

private fun checkedQuote(quote: String, device: Boolean): String =
    if (device && quote.startsWith(LEADING_AND, ignoreCase = true)) quote.drop(LEADING_AND.length) else quote

fun checkF2(
    answer: JsonElement?, note: String, labels: List<String>, device: Boolean = false, onScreenLabel: String? = null,
): JsonObject? {
    val result = answer.objectWithKeys("marks") ?: return null
    val marks = result["marks"] as? JsonArray ?: return null
    val limit = ReturnRules.aiLimit("mark_text_max_length")
    val kinds = markKinds
    val words = contentWords(note)
    val onlyPart = if (device) labels.singleOrNull() else null
    val cardPart = labels.firstOrNull { it == onScreenLabel }
    fun namesPart(label: String, inWords: List<String>, allowTypo: Boolean = false): Boolean =
        contentWords(label).any { part -> inWords.any { part == it || allowTypo && oneLetterApart(part, it) } }
    fun assignedPart(label: String, quote: String): String? {
        if (onlyPart != null) return onlyPart
        val known = label in labels
        if (cardPart != null && (label == cardPart || device && !known)) {
            val quoteWords = contentWords(quote)
            val namesOtherPart = !namesPart(cardPart, quoteWords) &&
                labels.any { it != cardPart && namesPart(it, quoteWords) }
            return if (namesOtherPart) null else cardPart
        }
        return label.takeIf { known && namesPart(it, words, allowTypo = device) }
    }
    val checked = buildList {
        for (row in marks) {
            val mark = row.objectWithKeys("part_label", "text", "kind") ?: return null
            val label = mark["part_label"].strictText() ?: return null
            val text = mark["text"].strictText() ?: return null
            if (mark["kind"].strictText() !in kinds) return null
            if (exactQuote(note, text, limit) && (!device || !isNoDamageNoteQuote(note, text))) {
                val quote = checkedQuote(text, device)
                if (quote.isBlank()) continue
                val part = assignedPart(label, quote)
                add(JsonObject(mark + mapOf(
                    "part_label" to JsonPrimitive(part ?: label),
                    "text" to JsonPrimitive(quote),
                    "kind" to checkedKind(mark.getValue("kind"), quote, device),
                    "needs_pick" to JsonPrimitive(part == null),
                )))
            }
        }
    }
    return buildJsonObject { put("marks", JsonArray(checked)) }
}

fun checkF3(answer: JsonElement?, back: String, out: String = "", device: Boolean = false): JsonObject? {
    val part = answer.objectWithKeys("same", "changes") ?: return null
    return readPart(part, markKinds)?.checked(listOf(out), listOf(back), device)
}

fun checkF4(answer: JsonElement?, kit: List<PartNotes>, fallback: JsonObject): JsonObject {
    val result = answer.objectWithKeys("parts") ?: return fallback
    val parts = result["parts"] as? JsonArray ?: return fallback
    val kinds = markKinds
    val modelByPart = mutableMapOf<String, PartAnswer>()
    for (row in parts) {
        val part = row.objectWithKeys("part_id", "same", "changes") ?: return fallback
        val id = part["part_id"].strictText() ?: return fallback
        // Validate every row, including rows outside the kit.
        modelByPart[id] = readPart(part, kinds) ?: return fallback
    }

    val fallbackByPart = fallback.getValue("parts").jsonArray.map { it.jsonObject }
        .associateBy { it.getValue("part_id").jsonPrimitive.content }
    val checked = kit.mapNotNull { part ->
        val answerPart = modelByPart[part.part_id] ?: return@mapNotNull fallbackByPart[part.part_id]
        JsonObject(answerPart.checked(part.out, part.back) + ("part_id" to JsonPrimitive(part.part_id)))
    }
    return buildJsonObject { put("parts", JsonArray(checked)) }
}

private data class PartAnswer(val same: Boolean, val changes: List<JsonObject>) {
    fun checked(out: List<String>, back: List<String>, device: Boolean = false): JsonObject {
        val limit = ReturnRules.aiLimit("quote_max_length")
        fun repeatsBefore(quote: String) = out.any { restates(it, quote) || device && explicitlyRestates(it, quote) }
        fun onlyDeviceNoDamage(quote: String) = device && onlyNoDamageClauses(quote)
        val checked = changes.filter { change ->
            val quote = change.getValue("quote").jsonPrimitive.content
            !saysNoDamage(quote) && !onlyDeviceNoDamage(quote) && !(device && onlyReportsReturn(quote)) &&
                !repeatsBefore(quote) &&
                back.any { note -> exactQuote(note, quote, limit) && !onlyDeviceNoDamage(note) && !repeatsBefore(note) }
        }.mapNotNull { change ->
            val quote = checkedQuote(change.getValue("quote").jsonPrimitive.content, device)
            if (quote.isBlank()) return@mapNotNull null
            JsonObject(change + mapOf(
                "quote" to JsonPrimitive(quote),
                "kind" to checkedKind(change.getValue("kind"), quote, device),
                "status" to JsonPrimitive(MarkStatus.unsure.name),
            ))
        }
        // "Same" only when the model said so, or every after note says nothing new. A change dropped for a bad quote
        // does not make the notes the same.
        val unchanged = back.isNotEmpty() &&
            back.all { note -> saysNoDamage(note) || onlyDeviceNoDamage(note) || repeatsBefore(note) }
        return buildJsonObject {
            put("same", checked.isEmpty() && (same || unchanged))
            put("changes", JsonArray(checked))
        }
    }
}

private fun readPart(part: JsonObject, kinds: Set<String>): PartAnswer? {
    val same = part["same"].strictBoolean() ?: return null
    val changes = part["changes"] as? JsonArray ?: return null
    val validChanges = changes.map { row ->
        val change = row.objectWithKeys("quote", "kind") ?: return null
        if (change["quote"].strictText() == null || change["kind"].strictText() !in kinds) return null
        change
    }
    return PartAnswer(same, validChanges)
}

private fun exactQuote(note: String, quote: String, limit: Int): Boolean =
    returnWord.containsMatchIn(quote) && quote in note && quote.codePointLength() <= limit

private fun JsonElement?.objectWithKeys(vararg names: String): JsonObject? =
    (this as? JsonObject)?.takeIf { it.keys == names.toSet() }
