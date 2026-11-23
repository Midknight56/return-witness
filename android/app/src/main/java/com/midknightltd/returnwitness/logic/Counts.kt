package com.midknightltd.returnwitness.logic

import kotlinx.serialization.Serializable

@Serializable
data class MissingPart(val part_id: String, val label: String, val missing: Int)

@Serializable
data class ReturnCount(val counts: Counts, val missing: List<MissingPart>)

fun validateConfirmedCount(confirmed: ConfirmedObservation) {
    val (min, max) = ReturnRules.returnLimit("confirmed_count_min") to ReturnRules.returnLimit("confirmed_count_max")
    require(confirmed.count in min..max) { "Confirmed count is out of range" }
    require(confirmed.present || confirmed.count == 0) { "An absent part must have a zero count" }
}

fun countReturn(kit: Kit, rental: Rental, observations: List<Observation>): ReturnCount {
    require(kit.kit_id == rental.kit_id && kit.version == rental.kit_version) { "Kit version does not match rental" }
    val parts = kit.parts.map { it.part_id }.toSet()
    val newest = mutableMapOf<Pair<Phase, String>, Observation>()

    for (observation in observations) {
        if (observation.rental_id != rental.id || observation.part_id !in parts) continue
        val confirmed = observation.confirmed ?: continue
        validateConfirmedCount(confirmed)
        val key = observation.phase to observation.part_id
        val previous = newest[key]
        if (previous == null || observation.at > previous.at) newest[key] = observation
    }

    var expected = 0
    var out = 0
    var back = 0
    val missing = mutableListOf<MissingPart>()
    for (part in kit.parts) {
        val countedBack = newest[Phase.BACK to part.part_id]?.confirmed?.count ?: 0
        expected += part.qty
        out += newest[Phase.OUT to part.part_id]?.confirmed?.count ?: 0
        back += countedBack
        if (countedBack < part.qty) {
            missing.add(MissingPart(part.part_id, part.label, part.qty - countedBack))
        }
    }
    return ReturnCount(Counts(expected, out, back), missing)
}
