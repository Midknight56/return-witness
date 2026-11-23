package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class PairTest {
    @Test fun oneSidedAndNewestPairs() {
        val out = domainRecords().record<Observation>("observations")
        val later = out.copy(id = "out-later", at = "2026-11-20T15:01:00.000Z")
        val back = out.copy(id = "back-front", phase = Phase.BACK, at = "2026-11-22T16:30:00.000Z")
        val olderBack = back.copy(id = "back-earlier", at = "2026-11-22T16:00:00.000Z")
        val cases = mapOf(
            "one_sided" to listOf(out, back.copy(id = "back-label", view = View.LABEL)),
            "newest" to listOf(later, out, back, olderBack,
                back.copy(part_id = "charger", id = "back-charger"),
                later.copy(rental_id = "different-rental", at = back.at),
                later.copy(id = "unconfirmed", at = back.at, confirmed = null),
                later.copy(id = "same-time")),
        )
        val expected = TestShared.fixture("logic/pair_cases.json")
        for ((name, observations) in cases) {
            val actual = pairObservations(out.rental_id, observations).map { pair ->
                buildJsonObject {
                    put("part_id", pair.part_id)
                    put("view", Json.encodeToJsonElement(pair.view))
                    put("out", pair.out?.id?.let(::JsonPrimitive) ?: JsonNull)
                    put("back", pair.back?.id?.let(::JsonPrimitive) ?: JsonNull)
                }
            }
            assertEquals(expected.getValue(name), JsonArray(actual), name)
        }
    }
}
