package com.midknightltd.returnwitness.logic

import java.io.File
import kotlinx.serialization.json.*
import kotlin.test.*

private val portNames = listOf("Records", "Counts", "Pair", "Marks", "Revisions", "KitVersion",
    "CloseGuard", "AiChecks", "CloudBody", "ReturnRules")

internal fun returnLogicFiles(): List<File> = portNames.map {
    File(TestShared.dir, "../android/app/src/main/java/com/midknightltd/returnwitness/logic/$it.kt")
}

internal val kotlinTokens = Regex(
    """/\*[\s\S]*?\*/|//[^\r\n]*|"{3}[\s\S]*?"{3}|"(?:\\[\s\S]|[^"\\])*"|'(?:\\[\s\S]|[^'\\])*'|`[^`]*`|(?:\d[\w.]*(?:[eE][+-]\d[\d_]*)?|\.\d[\w.]*)|[A-Za-z_]\w*|[{}]"""
)

class RulesSourcedTest {
    @BeforeTest fun install() = TestShared.install()

    @Test fun limitsComeFromRulesAndHaveSources() {
        for ((file, read) in listOf("return_rules" to ReturnRules::returnLimit, "ai_rules" to ReturnRules::aiLimit)) {
            val rules = Shared.json("rules/$file.json")
            assertTrue(rules.isNotEmpty())
            for ((key, row) in rules) {
                assertTrue(row.jsonObject.text("source").isNotBlank(), key)
                assertEquals(row.jsonObject.record<Int>("value"), read(key), key)
            }
        }
    }

    @Test fun noBareNumbersExceptZeroAndOne() {
        assertEquals(listOf("0x3c", ".5", "8"), bareNumbers(
            "/* 42 */ val f3 = \"50\" // 60\n val n = 0x3c + .5 + 0 + 1 + 8"
        ))
        for (file in returnLogicFiles()) {
            assertEquals(emptyList(), bareNumbers(file.readText()), file.name)
        }
    }

    private fun bareNumbers(source: String) = kotlinTokens.findAll(source).map { it.value }
        .filter { it.trimStart('.').first().isDigit() && it !in setOf("0", "1") }.toList()
}
