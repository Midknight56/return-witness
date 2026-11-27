package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class PairTest {
    @Test fun pairsFollowKitPartAndViewOrder() {
        val out = domainRecords().record<Observation>("observations")
        val kit = domainRecords().record<Kit>("kits")
        val (body, charger) = kit.parts
        val observations = listOf(
            out.copy(part_id = "unknown-z"),
            out.copy(part_id = charger.part_id),
            out.copy(part_id = body.part_id, view = View.LABEL),
            out.copy(part_id = "unknown-a"),
            out.copy(part_id = body.part_id, view = View.OTHER),
            out,
        )

        val pairs = pairObservations(out.rental_id, observations, kit)
        assertEquals(listOf(
            body.part_id to View.FRONT, body.part_id to View.LABEL, body.part_id to View.OTHER,
            charger.part_id to View.FRONT, "unknown-z" to View.FRONT, "unknown-a" to View.FRONT,
        ), pairs.map { it.part_id to it.view })
    }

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
