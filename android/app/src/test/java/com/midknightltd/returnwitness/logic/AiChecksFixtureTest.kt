package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.*
import org.junit.runner.RunWith
import org.junit.runners.Parameterized
import kotlin.test.*

@RunWith(Parameterized::class)
class AiChecksFixtureTest(
    private val feature: String,
    private val caseName: String,
    private val row: JsonObject,
) {
    companion object {
        @JvmStatic
        @Parameterized.Parameters(name = "{0} {1}")
        fun cases(): List<Array<Any>> = mapOf(
            "F1" to "f1_pictures", "F2" to "f2_notes", "F3" to "f3_pairs", "F4" to "f4_kits",
        ).flatMap { (feature, file) ->
            TestShared.cases(TestShared.fixture("ai/$file.json"), "cases").mapIndexed { index, row ->
                val label = row["name"] ?: row["note"] ?: row["back"]
                arrayOf<Any>(feature, "${index + 1} ${label?.jsonPrimitive?.content.orEmpty()}", row)
            }
        }
    }

    @BeforeTest fun install() = TestShared.install()

    @Test fun matchesSharedAnswer() {
        val answer = row.getValue("answer")
        val actual = when (feature) {
            "F1" -> checkF1(answer)
            "F2" -> checkF2(answer, row.text("note"), row.record("labels"))
            "F3" -> checkF3(answer, row.text("back"), row.text("out"))
            "F4" -> checkF4(answer, row.record("kit"), row.obj("fallback"))
            else -> error(feature)
        } ?: JsonNull
        val expected = if (feature != "F1") row.getValue("expected")
        else if (row.record<Boolean>("valid")) buildJsonObject { put("proposal", answer) }
        else JsonNull
        assertEquals(expected, actual, "$feature $caseName")
    }
}
