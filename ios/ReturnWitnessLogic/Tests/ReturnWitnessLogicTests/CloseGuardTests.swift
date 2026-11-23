import ReturnWitnessLogic
import Testing

struct CloseGuardTests {
  let rules = try! ReturnRules(shared: Fixtures.shared)

  @Test func allSignaturesAndEachMissingSignature() throws {
    let rental: Rental = try Fixtures.record("rentals")
    let golden = try Fixtures.fixture("logic/close_cases")
    var signed = rental.signed
    signed.backStaff = rental.dueAt
    signed.backRenter = rental.dueAt
    try Fixtures.equal(closeGuard(signed, closeReason: nil, rules: rules), golden["signed"])
    for key in [\Signed.outStaff, \.outRenter, \.backStaff, \.backRenter] {
      var missing = signed
      missing[keyPath: key] = nil
      try Fixtures.equal(closeGuard(missing, closeReason: nil, rules: rules), golden["missing"])
    }
  }

  @Test func typedReasonLengthAndBlankReasons() throws {
    let rental: Rental = try Fixtures.record("rentals")
    let golden = try Fixtures.fixture("logic/close_cases")
    for reason in ["x", String(repeating: "x", count: 200), String(repeating: "📝", count: 200)] {
      try Fixtures.equal(closeGuard(rental.signed, closeReason: reason, rules: rules), golden["reason"])
    }
    for reason in ["", "  ", "\u{FEFF}", String(repeating: "x", count: 201)] {
      try Fixtures.equal(closeGuard(rental.signed, closeReason: reason, rules: rules), golden["missing"])
    }
  }
}
