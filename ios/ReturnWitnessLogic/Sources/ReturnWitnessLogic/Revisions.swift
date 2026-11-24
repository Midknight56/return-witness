public enum ConfirmedEdit: Sendable {
  case labelText(String), note(String), present(Bool), count(Int)
}

public func editConfirmedField(
  _ observation: PartObservation, history: [Revision], edit: ConfirmedEdit, id: String, at: String, rules: ReturnRules
) throws -> (record: PartObservation, revisions: [Revision]) {
  var record = observation
  let field: String
  let old: String
  let new: String
  switch edit {
  case let .labelText(value):
    field = "label_text"
    old = record.confirmed.labelText
    new = value
    record.confirmed.labelText = value
  case let .note(value):
    field = "note"
    old = record.confirmed.note
    new = value
    record.confirmed.note = value
  case let .present(value):
    field = "present"
    old = String(record.confirmed.present)
    new = String(value)
    record.confirmed.present = value
  case let .count(value):
    field = "count"
    old = String(record.confirmed.count)
    new = String(value)
    record.confirmed.count = value
  }

  if old.utf8.elementsEqual(new.utf8) { return (observation, history) }
  switch edit {
  case .labelText where new.unicodeScalars.count > rules[.confirmedLabelMax],
       .note where new.unicodeScalars.count > rules[.confirmedNoteMax]:
    throw LogicError.invalidConfirmedText
  default: break
  }
  guard observation.revision < rules[.observationRevisionMax] else {
    throw LogicError.invalidObservationRevision
  }
  try validateConfirmedCount(record.confirmed, rules: rules)
  record.updatedAt = at
  record.revision += 1

  let change = Revision(
    id: id, rentalId: observation.rentalId, target: observation.id, field: "confirmed.\(field)",
    old: old, new: new, by: .staff, at: at
  )
  return (record, history + [change])
}
