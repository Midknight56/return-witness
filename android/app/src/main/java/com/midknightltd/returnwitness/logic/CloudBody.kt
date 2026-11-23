package com.midknightltd.returnwitness.logic

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import kotlin.math.floor

@Serializable
data class PartNotes(val part_id: String, val out: List<String>, val back: List<String>)

fun cloudBody(feature: String, input: JsonObject): JsonObject = when (feature) {
    "F1" -> {
        require(input["consent"].strictBoolean() == true) { "Picture upload needs explicit consent" }
        buildJsonObject {
            put("part_label", cloudText(input["part_label"]))
            put("image", cloudText(input["image"]))
        }
    }
    "F4" -> buildJsonObject {
        put("parts", input.arrayOfObjects("parts") { part ->
            buildJsonObject {
                put("part_id", cloudText(part["part_id"]))
                put("out", part.arrayOfText("out"))
                put("back", part.arrayOfText("back"))
            }
        })
    }
    "F5" -> buildJsonObject {
        val counts = requireNotNull(input["counts"] as? JsonObject) { "Expected counts" }
        put("counts", buildJsonObject {
            put("expected", cloudCount(counts["expected"]))
            put("out", cloudCount(counts["out"]))
            put("back", cloudCount(counts["back"]))
        })
        put("missing", input.arrayOfObjects("missing") { item ->
            buildJsonObject {
                put("label", cloudText(item["label"]))
                put("missing", cloudCount(item["missing"]))
            }
        })
        put("marks", input.arrayOfObjects("marks") { mark ->
            buildJsonObject {
                put("text", cloudText(mark["text"]))
                put("status", cloudText(mark["status"]))
            }
        })
    }
    else -> throw IllegalArgumentException("Unknown cloud feature: $feature")
}

private fun JsonObject.cloudArray(key: String): JsonArray =
    requireNotNull(this[key] as? JsonArray) { "Expected an array for $key" }

private fun JsonObject.arrayOfText(key: String): JsonArray =
    JsonArray(cloudArray(key).map { JsonPrimitive(cloudText(it)) })

private fun JsonObject.arrayOfObjects(key: String, project: (JsonObject) -> JsonObject): JsonArray =
    JsonArray(cloudArray(key).map { project(requireNotNull(it as? JsonObject) { "Expected an object in $key" }) })

private fun cloudText(value: JsonElement?): String = requireNotNull(value.strictText()) { "Expected text" }

private fun cloudCount(value: JsonElement?): Long {
    val number = (value as? JsonPrimitive)?.takeUnless { it.isString }?.doubleOrNull
    // A JavaScript integer is safe only while adjacent double values are at most one apart.
    require(number != null && number >= 0 && number == floor(number) && Math.ulp(number) <= 1) { "Expected a count" }
    return number.toLong()
}

internal fun JsonElement?.strictText(): String? =
    (this as? JsonPrimitive)?.takeIf { it.isString }?.content

internal fun JsonElement?.strictBoolean(): Boolean? =
    (this as? JsonPrimitive)?.takeUnless { it.isString }?.booleanOrNull
