import ReturnWitnessLogic
import Testing

struct PairTests {
  @Test func oneSidedViewsAndNewestConfirmationPerPhase() throws {
    let out: PartObservation = try Fixtures.record("observations")
    let golden = try Fixtures.fixture("logic/pair_cases")
    var back = out
    back.id = "back-front"
    back.phase = .back
    back.at = "2026-11-22T16:30:00.000Z"
    var label = back
    label.id = "back-label"
    label.view = .label
    #expect(ids(pairObservations(out.rentalId, observations: [out, label])) == golden["one_sided"])
    var later = out
    later.id = "out-later"
    later.at = "2026-11-20T15:01:00.000Z"
    var older = back
    older.id = "back-earlier"
    older.at = "2026-11-22T16:00:00.000Z"
    var charger = back
    charger.id = "back-charger"
    charger.partId = "charger"
    var foreign = later
    foreign.rentalId = "different_rental"
    foreign.at = back.at
    #expect(ids(pairObservations(out.rentalId, observations: [later, out, back, older, charger, foreign])) == golden["newest"])
  }

  private func ids(_ pairs: [ObservationPair]) -> LogicJSON {
    .array(pairs.map { pair in
      .object([
        "part_id": .string(pair.partId), "view": .string(pair.view.rawValue),
        "out": pair.out.map { .string($0.id) } ?? .null, "back": pair.back.map { .string($0.id) } ?? .null,
      ])
    })
  }
}
