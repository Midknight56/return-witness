package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class MarksTest {
    @Test fun markStartsUnsureAndOnlyPersonCanChangeIt() {
        val raw = domainRecords().obj("marks")
        val mark = createMark(Json.decodeFromJsonElement<MarkFields>(JsonObject(raw - "status")))
        assertEquals(MarkStatus.unsure, mark.status)
        for (status in MarkStatus.entries) {
            assertEquals(status, setMarkStatus(mark, status, "person").status)
        }
        for (actor in listOf("model", "staff", "device", "cloud", "")) {
            assertFailsWith<IllegalArgumentException>(actor) { setMarkStatus(mark, MarkStatus.new, actor) }
        }
        assertEquals(MarkStatus.unsure, mark.status)
    }

    @Test fun statusesStayInsideTheSetter() {
        assertEquals(emptyList(), statusLiteralsOutsideSetter("""fun setMarkStatus() { return "known" }"""))
        assertEquals(listOf("\"new\""), statusLiteralsOutsideSetter("""val status = "new" """))
        for (file in returnLogicFiles()) {
            assertEquals(emptyList(), statusLiteralsOutsideSetter(file.readText()), file.name)
        }
    }

    private fun statusLiteralsOutsideSetter(source: String): List<String> {
        val setters = Regex("""\bfun\s+setMarkStatus\s*\([^)]*\)[^={]*\{""")
            .findAll(source).map { it.range.last }.toSet()
        var depth = 0
        return kotlinTokens.findAll(source).mapNotNull { match ->
            val token = match.value
            when {
                token == "{" && (depth > 0 || match.range.first in setters) -> depth++
                token == "}" && depth > 0 -> depth--
                depth == 0 && token.trim('"') in setOf("new", "known") && token.startsWith('"') -> return@mapNotNull token
            }
            null
        }.toList()
    }
}
