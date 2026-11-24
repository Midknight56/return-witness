import Foundation
import ReturnWitnessLogic
import Testing

struct CountsTests {
  let rules = try! ReturnRules(shared: Fixtures.shared)

  @Test func latestConfirmationAcrossViewsAndExtraParts() throws {
    let kit: Kit = try Fixtures.record("kits")
    let rental: Rental = try Fixtures.record("rentals")
    let out: PartObservation = try Fixtures.record("observations")
    let golden = try Fixtures.fixture("logic/counts_cases")
    var back = out
    back.phase = .back
    back.at = rental.dueAt
    var outLabel = out
    outLabel.view = .label
    var backLabel = back
    backLabel.view = .label
    var foreign = back
    foreign.rentalId = "another_rental"
    foreign.partId = "charger"
    var spare = back
    spare.partId = "spare"
    try Fixtures.equal(countReturn(kit, rental: rental, observations: [out, outLabel, back, backLabel, foreign, spare], rules: rules), golden["multiple_views"])
    var corrected = backLabel
    corrected.at = "2026-11-22T17:00:00.000Z"
    corrected.confirmed.count = 0
    corrected.confirmed.present = false
    try Fixtures.equal(countReturn(kit, rental: rental, observations: [corrected, out, back], rules: rules), golden["corrected_return"])
    back.confirmed.count = 2
    try Fixtures.equal(countReturn(kit, rental: rental, observations: [out, back], rules: rules), golden["extra_return"])
  }

  @Test func invalidAndMaximumCounts() throws {
    let kit: Kit = try Fixtures.record("kits")
    var rental: Rental = try Fixtures.record("rentals")
    var back: PartObservation = try Fixtures.record("observations")
    back.phase = .back
    for count in [-1, 100] {
      back.confirmed.count = count
      #expect(throws: LogicError.invalidConfirmedCount) { try countReturn(kit, rental: rental, observations: [back], rules: rules) }
    }
    #expect(throws: DecodingError.self) {
      try LogicJSON(json: #"{"label_text":"","note":"","present":true,"count":1.5}"#).decode(ConfirmedObservation.self)
    }
    back.confirmed.count = 99
    #expect(try countReturn(kit, rental: rental, observations: [back], rules: rules).counts.back == 99)
    rental.kitVersion += 1
    #expect(throws: LogicError.kitVersionMismatch) { try countReturn(kit, rental: rental, observations: [back], rules: rules) }
  }
}
