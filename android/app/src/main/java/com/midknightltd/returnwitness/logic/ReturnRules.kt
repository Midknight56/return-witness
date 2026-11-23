package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

object ReturnRules {
    fun returnLimit(key: String): Int = limit("return_rules", key)
    fun aiLimit(key: String): Int = limit("ai_rules", key)

    private fun limit(table: String, key: String): Int =
        Shared.json("rules/$table.json").getValue(key).jsonObject.getValue("value").jsonPrimitive.int
}

internal fun String.codePointLength(): Int = codePointCount(0, length)

// Match a run of non-whitespace using JavaScript's whitespace set.
internal val returnWord = Regex("[^\\p{Zs}\\uFEFF\\t\\n\\x0B\\f\\r\\u2028\\u2029]+")
