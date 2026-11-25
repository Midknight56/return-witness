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

data class NotCountedPart(val part_id: String, val label: String, val phase: Phase)

/**
 * A skip with no earlier count means "not counted", never "0 present". Such a row's newest "skipped" revision
 * gives a reason and its count is 0 (a skip that carries an earlier count keeps that count). Readers ignore it.
 */
fun notCountedIds(observations: List<Observation>, revisions: List<Revision>): Set<String> {
    val newest = mutableMapOf<String, Revision>()
    for (revision in revisions) {
        if (revision.field != "skipped") continue
        val previous = newest[revision.target]
        if (previous == null || revision.at >= previous.at) newest[revision.target] = revision
    }
    return observations.filter { it.confirmed?.count == 0 && !newest[it.id]?.new.isNullOrEmpty() }.map { it.id }.toSet()
}

fun countedRows(observations: List<Observation>, revisions: List<Revision>): List<Observation> {
    val skipped = notCountedIds(observations, revisions)
    return observations.filterNot { it.id in skipped }
}

/** The parts, for each side, that have a skipped row and no counted one: the lines that say Skipped. */
fun notCountedParts(kit: Kit, rental: Rental, observations: List<Observation>, revisions: List<Revision>): List<NotCountedPart> {
    val skipped = notCountedIds(observations, revisions)
    return kit.parts.flatMap { part ->
        listOf(Phase.OUT, Phase.BACK).mapNotNull { phase ->
            val rows = observations.filter {
                it.rental_id == rental.id && it.part_id == part.part_id && it.phase == phase && it.confirmed != null
            }
            if (rows.isNotEmpty() && rows.all { it.id in skipped }) NotCountedPart(part.part_id, part.label, phase) else null
        }
    }
}

fun countReturn(kit: Kit, rental: Rental, observations: List<Observation>, revisions: List<Revision> = emptyList()): ReturnCount {
    require(kit.kit_id == rental.kit_id && kit.version == rental.kit_version) { "Kit version does not match rental" }
    val parts = kit.parts.map { it.part_id }.toSet()
    val newest = mutableMapOf<Pair<Phase, String>, Observation>()

    // A part whose return was only skipped was not counted, so it is not called missing.
    val uncounted = notCountedParts(kit, rental, observations, revisions).filter { it.phase == Phase.BACK }.map { it.part_id }.toSet()
    for (observation in countedRows(observations, revisions)) {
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
        if (countedBack < part.qty && part.part_id !in uncounted) {
            missing.add(MissingPart(part.part_id, part.label, part.qty - countedBack))
        }
    }
    return ReturnCount(Counts(expected, out, back), missing)
}
