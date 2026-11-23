package com.midknightltd.returnwitness.logic

data class ConfirmedEdit(val record: Observation, val revisions: List<Revision>)

fun editConfirmedField(
    observation: Observation,
    history: List<Revision>,
    field: String,
    value: Any,
    id: String,
    at: String,
): ConfirmedEdit {
    val confirmed = requireNotNull(observation.confirmed)
    val (previous, changed) = when (field) {
        "label_text" -> confirmed.label_text to confirmed.copy(label_text = requireNotNull(value as? String))
        "note" -> confirmed.note to confirmed.copy(note = requireNotNull(value as? String))
        "present" -> confirmed.present to confirmed.copy(present = requireNotNull(value as? Boolean))
        "count" -> confirmed.count to confirmed.copy(count = requireNotNull(value as? Int))
        else -> throw IllegalArgumentException("Unknown confirmed field: $field")
    }
    if (previous == value) return ConfirmedEdit(observation, history)
    if (value is String) {
        val limit = if (field == "note") "confirmed_note_max" else "confirmed_label_max"
        require(value.codePointLength() <= ReturnRules.returnLimit(limit)) { "Confirmed text is too long" }
    }
    require(observation.revision < ReturnRules.returnLimit("observation_revision_max")) {
        "Observation revision is out of range"
    }
    validateConfirmedCount(changed)

    val record = observation.copy(confirmed = changed, updated_at = at, revision = observation.revision + 1)
    val revision = Revision(id, observation.rental_id, observation.id, "confirmed.$field",
        previous.toString(), value.toString(), RevisionAuthor.STAFF, at)
    return ConfirmedEdit(record, history + revision)
}
