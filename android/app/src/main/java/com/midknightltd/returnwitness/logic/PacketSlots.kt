package com.midknightltd.returnwitness.logic

import java.text.Normalizer
import kotlinx.serialization.json.*

/** [side] is who wrote a model's summary; the built in one has none. */
data class PacketSummary(val body: String, val source: String, val reason: String? = null, val side: Side? = null)

private val slotsPattern = Regex("""\{\{([^{}]*)\}\}""")
private val braces = Regex("""\{\{|\}\}""")
private val fieldPattern = Regex("""\{([a-z]+)\}""")
private val numberPattern = Regex("""[+\-−]?(?:(?:\p{Nd}+(?:,\p{Nd}{3})+|\p{Nd}+)(?:\.\p{Nd}+)?|\.\p{Nd}+)(?:[eE][+\-]?\p{Nd}+)?|\p{N}+""")
private val digitHyphen = Regex("""(?<=\p{Nd})-(?=\p{Nd})""")
private val amountOrBlame = Regex(
    """\p{Sc}|\b(?:money|fees?|charges?|charged|charging fees?|costs?|paid|pay|payment|prices?|fines?|penalt(?:y|ies)|liable|liability|fault|blame[ds]?|responsib(?:le|ility)|caused|dollars?|euros?|pounds? sterling|usd|eur|gbp)\b""",
    RegexOption.IGNORE_CASE,
)
private val numberWords = ("zero one two three four five six seven eight nine ten eleven twelve thirteen " +
    "fourteen fifteen sixteen seventeen eighteen nineteen").split(' ')
private val largerWords = ("twenty thirty forty fifty sixty seventy eighty ninety hundred thousand " +
    "million billion trillion").split(' ')
private val wordOptions = (numberWords + largerWords).joinToString("|")
private val wordNumbers = Regex("""\b(?:$wordOptions)(?:[ -]+(?:$wordOptions))*\b""", RegexOption.IGNORE_CASE)
private val countLabel = Regex("""\b(expected|out|back|missing)(?:[ \t]+parts?)?(?:[ \t]*:[ \t]*|[ \t]+)\z""")
private val missingAfter = Regex("""^[ \t]+(?:parts?[ \t]+)?(?:(?:is|are)[ \t]+)?missing\b""")
private val wordCharacter = Regex("""^[\p{L}\p{N}_]""")

// A hyphen between digits separates numbers, as in an asset label.
private fun normalizeNumbers(text: String) =
    digitHyphen.replace(Normalizer.normalize(text, Normalizer.Form.NFKC), " ").lowercase()

private fun numericValue(token: String) = token.replace(",", "").replace('−', '-').toDoubleOrNull()

private fun numbersMatch(body: String, facts: JsonObject): Boolean {
    val missing = facts.getValue("missing").jsonArray.map { it.jsonObject }
    val marks = facts.getValue("marks").jsonArray.map { it.jsonObject }
    val parts = missing.map {
        normalizeNumbers(it.getValue("label").jsonPrimitive.content) to it.getValue("missing").jsonPrimitive.double
    }
    val factText = (parts.map { it.first } + marks.map { normalizeNumbers(it.getValue("text").jsonPrimitive.content) })
        .filter { it.isNotBlank() }
    val counts = facts.getValue("counts").jsonObject.mapValues { it.value.jsonPrimitive.double }
    val allowed = (counts.values + parts.map { it.second } +
        factText.flatMap { text -> numberPattern.findAll(text).mapNotNull { numericValue(it.value) }.toList() }).toSet()
    val copiedWords = factText.flatMap { text -> wordNumbers.findAll(text).map { it.value }.toList() }.toSet()
    val draft = normalizeNumbers(body)
    val missingTotal = parts.sumOf { it.second }

    fun matchesCount(match: MatchResult, value: Double, matchesFacts: Boolean): Boolean {
        val start = match.range.first
        val end = match.range.last + 1
        val before = draft.substring(0, start)
        val after = draft.substring(end)
        val prefix = countLabel.find(before)
        val suffix = missingAfter.find(after)
        val field = prefix?.groupValues?.get(1)
        val claimStart = prefix?.range?.first ?: start
        val claimEnd = if (prefix != null) end else end + (suffix?.value?.length ?: 0)
        // A count phrase copied inside a part label or mark is descriptive text.
        if (factText.any { text ->
                val position = draft.indexOf(text, (claimEnd - text.length).coerceAtLeast(0))
                position in 0..claimStart
            }) return matchesFacts

        if (field != null) counts[field]?.let { return value == it }
        val rest = after.trimStart()
        val beforeLabel = before.trimEnd()
        // Keep both total and per-part forms, such as “Missing: 1 Cap” and “1 Cap is missing”.
        val part = parts.firstOrNull { (label, _) ->
            val name = label.trim()
            val tail = rest.drop(name.length)
            name.isNotEmpty() && ((suffix != null && beforeLabel.endsWith("$name:")) ||
                (rest.startsWith(name) && !wordCharacter.containsMatchIn(tail) &&
                    (field == "missing" || missingAfter.containsMatchIn(tail))))
        }
        if (field != "missing" && suffix == null && part == null) return matchesFacts
        return value == (part?.second ?: missingTotal)
    }

    return numberPattern.findAll(draft).all { match ->
        val value = numericValue(match.value)
        value != null && value.isFinite() && matchesCount(match, value, value in allowed)
    } && wordNumbers.findAll(draft).all { match ->
        val value = numberWords.indexOf(match.value).toDouble()
        matchesCount(match, value, match.value in copiedWords || value in allowed)
    }
}

private val sentenceEnd = Regex("""[.!?](?=\s|$)|\n""")
private val trailingStops = Regex("""[.!?\s]+$""")
private fun plainWords(text: String) = Normalizer.normalize(text, Normalizer.Form.NFKC).lowercase()
private fun holdsName(text: String, name: String) =
    Regex("""(?<![\p{L}\p{N}_])${Regex.escape(name)}(?![\p{L}\p{N}_])""").containsMatchIn(text)

/** A sentence that repeats a mark may name only the mark's own part: no other part, and nothing "missing" (as web). The
 *  parts' names and each mark's part come from [input] and stay on the device; the cloud body drops them. */
private fun marksStayWithTheirPart(body: String, facts: JsonObject, input: JsonObject): Boolean {
    val draft = plainWords(body)
    val ends = sentenceEnd.findAll(draft).map { it.range.first }.toList()
    val parts = ((input["parts"] as? JsonArray).orEmpty().map { it.jsonPrimitive.content } +
        facts.getValue("missing").jsonArray.map { it.jsonObject.getValue("label").jsonPrimitive.content })
        .map { plainWords(it).trim() }
    return (input["marks"] as? JsonArray).orEmpty().map { it.jsonObject }.all { mark ->
        val words = plainWords(mark["text"].strictText().orEmpty()).replace(trailingStops, "").trim()
        val own = plainWords(mark["part"].strictText().orEmpty()).trim()
        words.isEmpty() || generateSequence(draft.indexOf(words).takeIf { it >= 0 }) { at ->
            draft.indexOf(words, at + words.length).takeIf { it >= 0 }
        }.all { at ->
            val start = (ends.lastOrNull { it < at } ?: -1) + 1
            val end = ends.firstOrNull { it >= at + words.length } ?: draft.length
            // The sentence without the mark's own words, which may name a part themselves.
            val rest = draft.substring(start, at) + " " + draft.substring(at + words.length, end)
            !holdsName(rest, "missing") && parts.none { it.isNotEmpty() && it != own && holdsName(rest, it) }
        }
    }
}

private fun fillSlots(body: String, values: Map<String, String?>): String? {
    val used = mutableSetOf<String>()
    val filled = slotsPattern.replace(body) { match ->
        val key = match.groupValues[1]
        values[key]?.takeIf { it.isNotBlank() }?.also { used.add(key) } ?: match.value
    }
    return filled.takeIf { used == values.keys && !braces.containsMatchIn(it) }
}

/** The packet's words in order: the code's heading and facts, then a model's summary without its own copy of the
 *  heading, so the packet says it once. */
fun packetText(facts: String, draft: String?): List<String> =
    listOfNotNull(facts, draft?.let { withoutHeading(it, facts) }?.takeIf(String::isNotBlank))

private fun withoutHeading(model: String, facts: String): String {
    val heading = facts.substringBefore('\n').trim()
    val body = model.trimStart()
    return if (heading.isNotEmpty() && body.startsWith(heading)) body.removePrefix(heading).trimStart() else model
}

fun checkF5(answer: JsonElement?, input: JsonObject, slots: JsonObject): PacketSummary {
    val facts = cloudBody("F5", input)
    val values = listOf("SHOP", "DATE").associateWith { slots[it].strictText() }
    // The skipped parts are the device's own lines: they are not part of what a model is asked.
    val skipped = (input["skipped"] as? JsonArray).orEmpty().map { it.jsonObject }
        .map { skippedLine(it.getValue("label").jsonPrimitive.content, it.getValue("phase").jsonPrimitive.content) }
    fun fallback(reason: String) = PacketSummary(builtinPacket(facts, values, skipped), "builtin", reason)
    val raw = (answer as? JsonObject)?.takeIf { it.keys == setOf("body") }?.get("body").strictText()
    if (raw.isNullOrBlank()) return fallback("schema")
    val body = fillSlots(raw, values) ?: return fallback("slots")
    if (!numbersMatch(raw, facts)) return fallback("number")
    if (amountOrBlame.containsMatchIn(raw)) return fallback("wording")
    if (!marksStayWithTheirPart(raw, facts, input)) return fallback("wording")
    return PacketSummary(body, "model")
}

/** "Charger (Back): Skipped", in the shared words. */
fun skippedLine(label: String, phase: String): String {
    val words = Shared.json("tables/strings.domain.en.json")
    return "$label (${words.getValue("pair.$phase").jsonPrimitive.content}): ${words.getValue("capture.skipped").jsonPrimitive.content}"
}

private fun builtinPacket(facts: JsonObject, slots: Map<String, String?>, skipped: List<String>): String {
    val words = Shared.json("tables/strings.domain.en.json")
    fun word(key: String) = words.getValue("packet.$key").jsonPrimitive.content
    fun line(key: String, values: Map<String, String>) =
        fieldPattern.replace(word(key)) { values[it.groupValues[1]] ?: it.value }
    fun safeSlot(key: String, fallback: String) =
        slots[key]?.takeIf { it.isNotBlank() && !braces.containsMatchIn(it) } ?: word(fallback)

    return buildList {
        add(fillSlots(word("template"), mapOf("SHOP" to safeSlot("SHOP", "shop_fallback"),
            "DATE" to safeSlot("DATE", "date_fallback"))) ?: word("template"))
        add(line("counts", facts.getValue("counts").jsonObject.mapValues { it.value.jsonPrimitive.content }))
        facts.getValue("missing").jsonArray.forEach { item ->
            val row = item.jsonObject
            add(line("missing", mapOf("label" to row.getValue("label").jsonPrimitive.content,
                "n" to row.getValue("missing").jsonPrimitive.content)))
        }
        addAll(skipped)
        facts.getValue("marks").jsonArray.forEach { item ->
            val row = item.jsonObject
            val status = row.getValue("status").jsonPrimitive.content
            add(line("mark", mapOf("status" to word("status.$status"), "text" to row.getValue("text").jsonPrimitive.content)))
        }
    }.joinToString("\n")
}
