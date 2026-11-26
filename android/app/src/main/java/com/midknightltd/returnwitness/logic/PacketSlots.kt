package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.*

/** [side] identifies the source of the closing sentence, when present. */
data class PacketSummary(val body: String, val source: String, val reason: String? = null, val side: Side? = null)

private val slotsPattern = Regex("""\{\{([^{}]*)\}\}""")
private val braces = Regex("""\{\{|\}\}""")
private val fieldPattern = Regex("""\{([a-z]+)\}""")
private val closingPattern = Regex("""Thank you(?: [A-Za-z]+)*\.""")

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
    val skipped = (input["skipped"] as? JsonArray).orEmpty().map { it.jsonObject }
        .map { skippedLine(it.getValue("label").jsonPrimitive.content, it.getValue("phase").jsonPrimitive.content) }
    val basic = builtinPacket(facts, values, skipped)
    val closing = (answer as? JsonObject)?.takeIf { it.keys == setOf("body") }
        ?.get("body").strictText()?.trim()
    if (closing.isNullOrEmpty()) return PacketSummary(basic, "builtin", "schema")

    val rules = Shared.json("rules/writing-words.json")
    val allowed = rules.getValue("words").jsonArray.map { it.jsonPrimitive.content }.toSet()
    val words = closing.dropLast(1).lowercase().split(' ')
    if (!closingPattern.matches(closing) || words.size > rules.getValue("maxWords").jsonPrimitive.int ||
        words.any { it !in allowed }
    ) return PacketSummary(basic, "builtin", "wording")
    return PacketSummary("$basic\n$closing", "model")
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
