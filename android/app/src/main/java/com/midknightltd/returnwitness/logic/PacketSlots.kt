package com.midknightltd.returnwitness.logic

import java.text.Normalizer
import kotlinx.serialization.json.*

data class PacketSummary(val body: String, val source: String, val reason: String? = null)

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

private fun numbers(text: String) =
    numberPattern.findAll(digitHyphen.replace(Normalizer.normalize(text, Normalizer.Form.NFKC), " "))
        .map { it.value.replace(",", "").replace('−', '-').toDoubleOrNull() }

private fun numbersMatch(body: String, facts: JsonObject): Boolean {
    val missing = facts.getValue("missing").jsonArray.map { it.jsonObject }
    val marks = facts.getValue("marks").jsonArray.map { it.jsonObject }
    val words = missing.map { it.getValue("label").jsonPrimitive.content } +
        marks.map { it.getValue("text").jsonPrimitive.content }
    val allowed = facts.getValue("counts").jsonObject.values.map { it.jsonPrimitive.double } +
        missing.map { it.getValue("missing").jsonPrimitive.double } +
        words.flatMap { numbers(it).filterNotNull().toList() }
    val copiedWords = words.flatMap { text -> wordNumbers.findAll(text.lowercase()).map { it.value }.toList() }.toSet()
    return numbers(body).all { it != null && it.isFinite() && it in allowed } &&
        wordNumbers.findAll(body.lowercase()).all { it.value in copiedWords || numberWords.indexOf(it.value).toDouble() in allowed }
}

private fun fillSlots(body: String, values: Map<String, String?>): String? {
    val used = mutableSetOf<String>()
    val filled = slotsPattern.replace(body) { match ->
        val key = match.groupValues[1]
        values[key]?.takeIf { it.isNotBlank() }?.also { used.add(key) } ?: match.value
    }
    return filled.takeIf { used == values.keys && !braces.containsMatchIn(it) }
}

fun checkF5(answer: JsonElement?, input: JsonObject, slots: JsonObject): PacketSummary {
    val facts = cloudBody("F5", input)
    val values = listOf("SHOP", "DATE").associateWith { slots[it].strictText() }
    fun fallback(reason: String) = PacketSummary(builtinPacket(facts, values), "builtin", reason)
    val raw = (answer as? JsonObject)?.takeIf { it.keys == setOf("body") }?.get("body").strictText()
    if (raw.isNullOrBlank()) return fallback("schema")
    val body = fillSlots(raw, values) ?: return fallback("slots")
    if (!numbersMatch(raw, facts)) return fallback("number")
    if (amountOrBlame.containsMatchIn(raw)) return fallback("wording")
    return PacketSummary(body, "model")
}

private fun builtinPacket(facts: JsonObject, slots: Map<String, String?>): String {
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
        facts.getValue("marks").jsonArray.forEach { item ->
            val row = item.jsonObject
            val status = row.getValue("status").jsonPrimitive.content
            add(line("mark", mapOf("status" to word("status.$status"), "text" to row.getValue("text").jsonPrimitive.content)))
        }
    }.joinToString("\n")
}
