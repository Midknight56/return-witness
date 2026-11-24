public struct ObservationPair: Equatable, Sendable {
  public let partId: String
  public let view: View
  public var out: PartObservation?
  public var back: PartObservation?
}

private struct PairKey: Hashable {
  let partId: String
  let view: View
}

public func pairObservations(_ rentalId: String, observations: [PartObservation]) -> [ObservationPair] {
  var positions: [PairKey: Int] = [:]
  var pairs: [ObservationPair] = []
  for observation in observations where observation.rentalId == rentalId {
    let key = PairKey(partId: observation.partId, view: observation.view)
    let index = positions[key] ?? pairs.count
    if index == pairs.count {
      positions[key] = index
      pairs.append(ObservationPair(partId: observation.partId, view: observation.view, out: nil, back: nil))
    }
    let phase = observation.phase == .out ? \ObservationPair.out : \.back
    let previous = pairs[index][keyPath: phase]
    if previous.map({ observation.at > $0.at }) ?? true {
      pairs[index][keyPath: phase] = observation
    }
  }
  return pairs
}
