package com.midknightltd.returnwitness.logic

data class ObservationPair(
    val part_id: String,
    val view: View,
    val out: Observation? = null,
    val back: Observation? = null,
)

fun pairObservations(rentalId: String, observations: List<Observation>): List<ObservationPair> {
    val pairs = linkedMapOf<Pair<String, View>, ObservationPair>()
    for (observation in observations) {
        if (observation.rental_id != rentalId || observation.confirmed == null) continue
        val key = observation.part_id to observation.view
        val pair = pairs.getOrPut(key) { ObservationPair(observation.part_id, observation.view) }
        val previous = when (observation.phase) {
            Phase.OUT -> pair.out
            Phase.BACK -> pair.back
        }
        if (previous == null || observation.at > previous.at) {
            pairs[key] = when (observation.phase) {
                Phase.OUT -> pair.copy(out = observation)
                Phase.BACK -> pair.copy(back = observation)
            }
        }
    }
    return pairs.values.toList()
}
