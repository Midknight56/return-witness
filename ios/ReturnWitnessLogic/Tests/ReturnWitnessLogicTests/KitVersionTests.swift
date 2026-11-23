import ReturnWitnessLogic
import Testing

struct KitVersionTests {
  let rules = try! ReturnRules(shared: Fixtures.shared)

  @Test func preservesTheVersionUsedByAnOpenRental() throws {
    let kit: Kit = try Fixtures.record("kits")
    var rental: Rental = try Fixtures.record("rentals")
    let golden = try Fixtures.fixture("logic/kit_version_cases")
    let sample = try #require(try Fixtures.fixture("logic/domain_records")["kits"]?.object)
    let newVersion = try #require(golden["new_version"]?.object)
    let sameVersion = try #require(golden["same_version"]?.object)
    for state: RentalState in [.out, .back] {
      rental.state = state
      let newer = try editKit(kit, name: newVersion["name"]?.text, rentals: [rental], at: rental.dueAt, rules: rules)
      try Fixtures.equal(newer, .object(sample.merging(newVersion) { _, new in new }))
      #expect(kitForRental([newer, kit], rental: rental) == kit)
      #expect(kitForRental([newer], rental: rental) == nil)
    }
    rental.state = .closed
    var other = rental
    other.state = .out
    other.kitId = "another_kit"
    var otherVersion = rental
    otherVersion.state = .out
    otherVersion.kitVersion += 1
    let updated = try editKit(kit, name: sameVersion["name"]?.text, rentals: [rental, other, otherVersion], at: rental.dueAt, rules: rules)
    try Fixtures.equal(updated, .object(sample.merging(sameVersion) { _, new in new }))
  }

  @Test func changesPartsOnlyByMakingANewVersion() throws {
    let kit: Kit = try Fixtures.record("kits")
    var rental: Rental = try Fixtures.record("rentals")
    rental.state = .closed
    var parts = kit.parts
    parts[0].assetTag = "TAG NEW"
    for rentals in [[], [rental]] {
      let newer = try editKit(kit, parts: parts, rentals: rentals, at: rental.dueAt, rules: rules)
      #expect(newer.version == kit.version + 1)
      #expect(newer.id == "\(kit.kitId)-v\(kit.version + 1)")
      #expect(newer.parts == parts)
      #expect(kitForRental([newer, kit], rental: rental) == kit)
    }
    let same = try editKit(kit, parts: kit.parts, rentals: [], at: rental.dueAt, rules: rules)
    #expect(same.version == kit.version)
  }

  @Test func rejectsPartCountsAndQuantitiesOutsideSchema() throws {
    let kit: Kit = try Fixtures.record("kits")
    let rental: Rental = try Fixtures.record("rentals")
    for parts in [[], Array(repeating: kit.parts[0], count: 61)] {
      #expect(throws: LogicError.invalidPartCount) { try editKit(kit, parts: parts, rentals: [], at: rental.dueAt, rules: rules) }
    }
    for qty in [-1, 100] {
      var part = kit.parts[0]
      part.qty = qty
      #expect(throws: LogicError.invalidPartQuantity) { try editKit(kit, parts: [part], rentals: [], at: rental.dueAt, rules: rules) }
    }
  }
}
