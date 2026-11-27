package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonPrimitive
import java.text.Normalizer

private val word = Regex("""[+\x{2212}-]?\p{N}+(?:[.,/\x{2013}-]\p{N}+)*|[\p{L}\p{M}\p{N}]+""")
private val letters = Regex("""\p{L}+""")
private val placeholderWord = Regex("""[\p{L}\p{M}\p{N}]+""")
private val number = Regex("""\p{N}""")
private val clauseBreak = Regex("[,;.!?\n]")
private val trailingPunctuation = Regex("[.!?]+$")
private val whitespace = Regex("""[\s\p{Z}]+""")
private const val unchangedSeparator = """[\s\p{Z},;:.!?]+"""
private val possession = Regex("""^(.+?)\b(?:has|have|had)\b(.+)$""", RegexOption.IGNORE_CASE)
private val wordRules get() = Shared.json("rules/ai_words.json")
private fun wordList(key: String) = wordRules.getValue(key).jsonArray.map { it.jsonPrimitive.content }

private fun placeholderWords(text: String) =
    placeholderWord.findAll(text.lowercase()).joinToString(" ") { it.value }

internal fun pictureText(text: String, label: Boolean): String {
    val words = placeholderWords(text)
    val placeholders = wordList(if (label) "empty_labels" else "empty_descriptions")
    return if (words.isEmpty() || placeholders.any { placeholderWords(it) == words }) "" else text
}

internal fun contentWords(text: String): List<String> {
    val filler = wordList("filler").toSet()
    return word.findAll(text.lowercase()).map { it.value }.filterNot { it in filler }.toList()
}

internal fun saysNoDamage(quote: String): Boolean {
    val words = contentWords(quote)
    return wordList("no_damage_quotes").any { contentWords(it) == words }
}

internal fun saysNoDeviceDamage(quote: String): Boolean {
    val normalized = quote.trim().lowercase().replace('’', '\'')
        .replace(trailingPunctuation, "").replace(whitespace, " ")
    return normalized in wordList("device_no_damage_quotes") ||
        wordList("device_no_damage_patterns").any { Regex(it).matches(normalized) }
}

internal fun onlyNoDamageClauses(quote: String): Boolean {
    val clauses = quote.split(clauseBreak).map(String::trim).filter(String::isNotEmpty)
    return clauses.isNotEmpty() && clauses.all { saysNoDamage(it) || saysNoDeviceDamage(it) }
}

internal fun namesScratch(quote: String): Boolean {
    val scratchWords = wordList("scratch_words").toSet()
    return contentWords(Normalizer.normalize(quote, Normalizer.Form.NFC)).any { it in scratchWords }
}

internal fun onlyReportsReturn(quote: String): Boolean {
    val words = quote.trim().lowercase().replace(trailingPunctuation, "").replace(whitespace, " ")
    val pattern = Regex(wordRules.getValue("device_return_pattern").jsonPrimitive.content)
    val exclusion = Regex(wordRules.getValue("device_return_exclusion").jsonPrimitive.content)
    return pattern.matches(words) && !exclusion.containsMatchIn(words) && !namesScratch(words)
}

internal fun explicitlyRestates(before: String, quote: String): Boolean {
    val trimmed = quote.trim()
    val phrase = wordList("unchanged_phrases").joinToString("|", "(?:", ")")
    val prefix = Regex("^$phrase$unchangedSeparator", RegexOption.IGNORE_CASE)
    val suffix = Regex("$unchangedSeparator$phrase[.!?]*$", RegexOption.IGNORE_CASE)
    val remainder = if (prefix.containsMatchIn(trimmed)) trimmed.replaceFirst(prefix, "")
        else trimmed.replaceFirst(suffix, "")
    return remainder != trimmed && restates(before, remainder, allowTypo = false)
}

internal fun restates(before: String, quote: String, allowTypo: Boolean = true): Boolean {
    val left = contentWords(before)
    val right = contentWords(quote)
    val orderWords = wordList("order_words").toSet()
    val exactWords = orderWords + wordList("number_words")
    val distinctWords = wordList("distinct_words").toSet()
    fun exact(value: String) = value in exactWords || number.containsMatchIn(value)
    fun typo(a: String, b: String) = !(a in distinctWords && b in distinctWords) &&
        a != b + "s" && b != a + "s" && oneLetterApart(a, b)
    fun matches(first: List<String>, second: List<String>) =
        first.isNotEmpty() && first.size == second.size && first.zip(second).all { (a, b) ->
            a == b || allowTypo && !exact(a) && !exact(b) && typo(a, b)
        }
    if (matches(left, right)) return true
    // Only reorder a single statement. Word order can move a count, negation or mark to another part.
    if ((left + right).any { it in orderWords } || listOf(before, quote).any {
            clauseBreak.containsMatchIn(it.trim().replace(trailingPunctuation, ""))
        }) return false
    fun asLocation(text: String): List<String> {
        val match = possession.matchEntire(text) ?: return emptyList()
        return contentWords(match.groupValues[2]) + "on" + contentWords(match.groupValues[1])
    }
    return matches(asLocation(before), right) || matches(left, asLocation(quote))
}

internal fun oneLetterApart(first: String, second: String): Boolean {
    if (!letters.matches(first) || !letters.matches(second)) return false
    val (short, long) = listOf(first.codePoints().toArray(), second.codePoints().toArray()).sortedBy { it.size }
    val min = wordRules.getValue("min_typo_letters").jsonPrimitive.content.toInt()
    if (short.size < min || long.size - short.size > 1) return false
    val index = short.indices.firstOrNull { short[it] != long[it] } ?: return true
    val from = if (short.size == long.size) index + 1 else index
    return short.drop(from) == long.drop(index + 1)
}
