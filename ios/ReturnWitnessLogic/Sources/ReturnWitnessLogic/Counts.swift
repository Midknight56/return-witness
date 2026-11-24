public struct MissingPart: Codable, Equatable, Sendable {
  public var partId: String
  public var label: String
  public var missing: Int

  enum CodingKeys: String, CodingKey {
    case label, missing
    case partId = "part_id"
  }
}

public struct ReturnCounts: Codable, Equatable, Sendable {
  public let counts: Counts
  public let missing: [MissingPart]
}

public func validateConfirmedCount(_ confirmed: ConfirmedObservation, rules: ReturnRules) throws {
  guard (rules[.confirmedCountMin]...rules[.confirmedCountMax]).contains(confirmed.count),
        confirmed.present || confirmed.count == 0 else {
    throw LogicError.invalidConfirmedCount
  }
}

public func countReturn(_ kit: Kit, rental: Rental, observations: [PartObservation], rules: ReturnRules) throws -> ReturnCounts {
  guard matchesVersion(kit, rental) else { throw LogicError.kitVersionMismatch }

  let parts = Set(kit.parts.map(\.partId))
  var newest: [Phase: [String: PartObservation]] = [:]
  for observation in observations where observation.rentalId == rental.id && parts.contains(observation.partId) {
    try validateConfirmedCount(observation.confirmed, rules: rules)
    let previous = newest[observation.phase]?[observation.partId]
    if previous.map({ observation.at > $0.at }) ?? true {
      newest[observation.phase, default: [:]][observation.partId] = observation
    }
  }

  var counts = Counts(expected: 0, out: 0, back: 0)
  var missing: [MissingPart] = []
  for part in kit.parts {
    let countedBack = newest[.back]?[part.partId]?.confirmed.count ?? 0
    counts.expected += part.qty
    counts.out += newest[.out]?[part.partId]?.confirmed.count ?? 0
    counts.back += countedBack
    if countedBack < part.qty {
      missing.append(MissingPart(partId: part.partId, label: part.label, missing: part.qty - countedBack))
    }
  }
  return ReturnCounts(counts: counts, missing: missing)
}
