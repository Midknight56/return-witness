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

public struct SkippedPart: Sendable {
  public let part: Part
  public let phase: Phase
}

public struct SkipHistory: Sendable {
  private let latest: [String: Revision]

  public init(_ revisions: [Revision] = []) {
    var latest: [String: Revision] = [:]
    for revision in revisions where revision.field == "skipped" {
      if let previous = latest[revision.target], previous.at > revision.at { continue }
      latest[revision.target] = revision
    }
    self.latest = latest
  }

  public func revision(for observation: PartObservation) -> Revision? { latest[observation.id] }

  public func isNotCounted(_ observation: PartObservation) -> Bool {
    observation.confirmed.count == 0 && revision(for: observation)?.new.isEmpty == false
  }

  /// A part and phase are skipped when every recorded view for them was uncounted.
  public func parts(in kit: Kit, rental: Rental, observations: [PartObservation]) -> [SkippedPart] {
    let rows = Dictionary(grouping: observations.filter { $0.rentalId == rental.id }, by: \.partId)
    return kit.parts.flatMap { part in
      Phase.allCases.compactMap { phase in
        let views = rows[part.partId, default: []].filter { $0.phase == phase }
        return !views.isEmpty && views.allSatisfy(isNotCounted) ? SkippedPart(part: part, phase: phase) : nil
      }
    }
  }
}

public func validateConfirmedCount(_ confirmed: ConfirmedObservation, rules: ReturnRules) throws {
  guard (rules[.confirmedCountMin]...rules[.confirmedCountMax]).contains(confirmed.count),
        confirmed.present || confirmed.count == 0 else {
    throw LogicError.invalidConfirmedCount
  }
}

public func countReturn(
  _ kit: Kit, rental: Rental, observations: [PartObservation], skips: SkipHistory = SkipHistory(), rules: ReturnRules
) throws -> ReturnCounts {
  guard matchesVersion(kit, rental) else { throw LogicError.kitVersionMismatch }

  let parts = Set(kit.parts.map(\.partId))
  let skippedBack = Set(skips.parts(in: kit, rental: rental, observations: observations)
    .filter { $0.phase == .back }.map { $0.part.partId })
  var newest: [Phase: [String: PartObservation]] = [:]
  for observation in observations where observation.rentalId == rental.id && parts.contains(observation.partId) {
    if skips.isNotCounted(observation) { continue }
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
    if countedBack < part.qty && !skippedBack.contains(part.partId) {
      missing.append(MissingPart(partId: part.partId, label: part.label, missing: part.qty - countedBack))
    }
  }
  return ReturnCounts(counts: counts, missing: missing)
}
