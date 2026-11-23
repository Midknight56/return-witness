package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.*
import org.junit.runner.RunWith
import org.junit.runners.Parameterized
import kotlin.test.*

internal inline fun <reified T> JsonObject.record(key: String): T = Json.decodeFromJsonElement(getValue(key))
internal fun JsonObject.obj(key: String) = getValue(key).jsonObject
internal fun JsonObject.text(key: String) = getValue(key).jsonPrimitive.content
internal fun domainRecords() = TestShared.fixture("logic/domain_records.json")

@RunWith(Parameterized::class)
class ReturnsFixtureTest(private val name: String) {
    companion object {
        @JvmStatic
        @Parameterized.Parameters(name = "{0}")
        fun names(): List<String> = (1..30).map { "r${it.toString().padStart(2, '0')}.json" }
    }

    @BeforeTest fun install() = TestShared.install()

    @Test fun countsMissingAndUnsureMarks() {
        val row = TestShared.fixture("returns/$name")
        val kit = row.record<Kit>("kit")
        val rental = row.record<Rental>("rental")
        val observations = row.record<List<Observation>>("observations")
        val expected = row.obj("expected")
        val counts = countReturn(kit, rental, observations)
        assertEquals(expected.record<Counts>("counts"), counts.counts, name)
        assertEquals(expected.record<List<MissingPart>>("missing"), counts.missing, name)
        val marks = row.getValue("marks").jsonArray.map { item ->
            val fields = JsonObject(item.jsonObject - "status")
            createMark(Json.decodeFromJsonElement<MarkFields>(fields))
        }
        assertEquals(row.record<List<Mark>>("marks"), marks, name)
        assertEquals(expected.record<List<String>>("unsure_mark_ids"),
            marks.filter { it.status == MarkStatus.unsure }.map { it.id }, name)
        for (mark in marks) {
            val source = observations.single { it.id == mark.quote_from }
            assertEquals(mark.rental_id, source.rental_id, name)
            assertEquals(mark.part_id, source.part_id, name)
            assertEquals(mark.first_seen, source.phase, name)
        }
    }
}

class CountsCasesTest {
    @BeforeTest fun install() = TestShared.install()

    @Test fun sharedCountCases() {
        val sample = domainRecords()
        val kit = sample.record<Kit>("kits")
        val rental = sample.record<Rental>("rentals")
        val out = sample.record<Observation>("observations")
        val back = out.copy(phase = Phase.BACK, at = rental.due_at)
        val corrected = back.copy(view = View.LABEL, at = "2026-11-22T17:00:00.000Z",
            confirmed = back.confirmed!!.copy(present = false, count = 0))
        val expected = TestShared.fixture("logic/counts_cases.json")
        val cases = mapOf(
            "multiple_views" to listOf(out, out.copy(view = View.LABEL), back, back.copy(view = View.LABEL),
                back.copy(rental_id = "other", part_id = "charger"), back.copy(part_id = "spare")),
            "extra_return" to listOf(out, back.copy(confirmed = back.confirmed!!.copy(count = 2))),
            "corrected_return" to listOf(corrected, out, back, back.copy(confirmed = null)),
        )
        for ((name, observations) in cases) {
            assertEquals(expected.record<ReturnCount>(name), countReturn(kit, rental, observations), name)
        }
        assertFailsWith<IllegalArgumentException> { countReturn(kit, rental.copy(kit_version = 2), emptyList()) }
    }

    @Test fun invalidConfirmedCountsAreRejected() {
        val row = domainRecords()
        val confirmed = row.record<Observation>("observations").confirmed!!
        for (badCount in listOf(-1, 100)) {
            assertFailsWith<IllegalArgumentException> { validateConfirmedCount(confirmed.copy(count = badCount)) }
        }
        assertFailsWith<IllegalArgumentException> { validateConfirmedCount(confirmed.copy(present = false)) }
        validateConfirmedCount(confirmed.copy(count = 99))
        val raw = row.obj("observations")
        for (badCount in listOf(null, JsonPrimitive(1.5))) {
            val fields = raw.obj("confirmed") - "count"
            val invalid = JsonObject(raw + ("confirmed" to JsonObject(
                if (badCount == null) fields else fields + ("count" to badCount))))
            assertFailsWith<IllegalArgumentException> { Json.decodeFromJsonElement<Observation>(invalid) }
        }
    }
}
