package com.midknightltd.returnwitness.data

import com.midknightltd.hybridkit.guard.*
import com.midknightltd.hybridkit.text.plainAnswer
import com.midknightltd.returnwitness.ui.S
import kotlinx.serialization.json.*

internal fun deviceReadGuard(source: SchemaSource) = SchemaGuard { file ->
    val text = source.read(file)
    if (file !in deviceGuardFields) text
    else {
        val schema = Json.parseToJsonElement(text).jsonObject
        val properties = schema.getValue("properties").jsonObject.mapValues { (_, definition) ->
            val field = definition.jsonObject
            JsonObject(field + ("type" to JsonArray(listOf(field.getValue("type"), JsonPrimitive("null")))))
        }
        JsonObject(schema + ("properties" to JsonObject(properties))).toString()
    }
}

internal data class ReturnAnswerShape(val value: JsonObject, val leftOut: List<LeftOut> = emptyList()) {
    fun notices(list: String): List<String> = buildList {
        if (value.values.any { it == JsonNull }) add(S("reason.required_fields"))
        val prefix = "/$list/"
        for ((path, raw) in leftOut) {
            if (!path.startsWith(prefix)) continue
            val index = path.removePrefix(prefix).toIntOrNull() ?: continue
            val row = raw as? JsonObject
            add(leftOutNotice(row?.get("text") ?: row?.get("quote"), index))
        }
    }
}

internal fun leftOutNotice(raw: JsonElement?, index: Int): String {
    val name = (raw as? JsonPrimitive)?.takeIf { it.isString }?.content?.let(::plainAnswer).orEmpty().trim()
    val entry = name.ifBlank { "${S("reason.read_entry")} ${index + 1}" }
    return "${S("reason.read_left_out")} $entry"
}

internal fun readReturnAnswerShape(
    guard: SchemaGuard,
    file: String,
    text: String,
    device: Boolean,
    deviceGuard: SchemaGuard,
): ReturnAnswerShape? {
    val answer = guard.shape(file, text) as? JsonObject ?: return null
    if (!device || file !in deviceGuardFields) return answer.takeIf { guard.check(file, it).ok }?.let { ReturnAnswerShape(it) }
    val fields = deviceGuardFields.getValue(file)
    if (fields.none(answer::containsKey)) return null
    val withBlanks = JsonObject(fields.associateWith { answer[it] ?: JsonNull } + answer)
    val repaired = deviceGuard.salvageDeviceAnswer(file, withBlanks) as? SalvageResult.Ok ?: return null
    return ReturnAnswerShape(repaired.value.jsonObject, repaired.leftOut)
}

private val deviceGuardFields = mapOf(
    "ai/f1_picture.schema.json" to listOf("object", "label_text", "marks"),
    "ai/f2_note_marks.schema.json" to listOf("marks"),
    "ai/f3_compare_part.schema.json" to listOf("same", "changes"),
)
