import Foundation
import ReturnWitnessLogic
import Testing

struct ReturnsTests {
  let rules = try! ReturnRules(shared: Fixtures.shared)
  let schemas = try! DomainSchemas(shared: Fixtures.shared)
  static let files = (1...30).map { String(format: "r%02d", $0) }

  @Test func allReturnsAndMissingAccessoryCoverage() throws {
    let folder = Fixtures.shared.appending(path: "fixtures/returns")
    let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".json") }.sorted()
    #expect(files == Self.files.map { $0 + ".json" })
    let missingCases = try Self.files.map { try Fixtures.fixture("returns/\($0)") }
      .filter { ($0["expected"]?["missing"]?.array?.count ?? 0) > 0 }
    #expect(missingCases.count >= 12)
  }

  @Test(arguments: files) func countsMissingPartsAndUnsureMarks(file: String) throws {
    let item = try Fixtures.fixture("returns/\(file)")
    let kitJSON = try #require(item["kit"])
    let rentalJSON = try #require(item["rental"])
    let kit = try kitJSON.decode(Kit.self)
    let rental = try rentalJSON.decode(Rental.self)
    #expect(schemas.isValid(kitJSON, schema: "kit.schema.json"))
    #expect(schemas.isValid(rentalJSON, schema: "rental.schema.json"))
    #expect(rental.kitId == kit.kitId)
    #expect(rental.kitVersion == kit.version)
    let observations = try #require(item["observations"]?.array).map { json in
      #expect(schemas.isValid(json, schema: "observation.schema.json"))
      let observation = try json.decode(PartObservation.self)
      #expect(observation.rentalId == rental.id)
      #expect(kit.parts.first { $0.partId == observation.partId }?.views.contains(observation.view) == true)
      return observation
    }
    let marks = try #require(item["marks"]?.array).map { json in
      #expect(schemas.isValid(json, schema: "mark.schema.json"))
      let mark = try json.decode(Mark.self)
      let quote = observations.first { $0.id == mark.quoteFrom }
      #expect(quote?.rentalId == mark.rentalId)
      #expect(quote?.partId == mark.partId)
      #expect(quote?.phase == mark.firstSeen)
      return mark
    }
    let actualMarks = marks.map(createMark)
    #expect(actualMarks == marks)
    let expected = try #require(item["expected"])
    let counted = try countReturn(kit, rental: rental, observations: observations, rules: rules)
    try Fixtures.equal(counted.counts, expected["counts"])
    try Fixtures.equal(counted.missing, expected["missing"])
    try Fixtures.equal(actualMarks.filter { $0.status == .unsure }.map(\.id), expected["unsure_mark_ids"])
  }

  @Test func confirmedCountIsRequired() throws {
    let item = try Fixtures.fixture("returns/r02")
    var observation = try #require(item["observations"]?.array?.first?.object)
    var confirmed = try #require(observation["confirmed"]?.object)
    confirmed.removeValue(forKey: "count")
    observation["confirmed"] = .object(confirmed)
    #expect(!schemas.isValid(.object(observation), schema: "observation.schema.json"))
  }

  @Test func recordEditsKeepExplicitNullDeviceFields() throws {
    let sample = try Fixtures.fixture("logic/domain_records")
    var original = try #require(sample["observations"]?.object)
    original["photo_local_id"] = .null
    let observation = try LogicJSON.object(original).decode(PartObservation.self)
    let prior: Revision = try Fixtures.record("revisions")
    let result = try editConfirmedField(
      observation, history: [], edit: .count(0), id: prior.id, at: prior.at, rules: rules
    )
    let encoded = try LogicJSON(encoding: result.record)
    #expect(encoded["photo_local_id"] == .null)
    #expect(encoded["image"] == nil)
    #expect(schemas.isValid(encoded, schema: "observation.schema.json"))
  }

  @Test func signedReturnWithEightPartsAndOneMissingCharger() throws {
    let item = try Fixtures.fixture("returns/r01")
    let kit = try #require(item["kit"]).decode(Kit.self)
    let rental = try #require(item["rental"]).decode(Rental.self)
    #expect(kit.parts.count == 8)
    #expect(item["expected"]?["missing"] == .array([.object([
      "part_id": .string("charger"), "label": .string("Battery charger"), "missing": .number(1),
    ])]))
    #expect(item["expected"]?["unsure_mark_ids"]?.array?.count == 1)
    #expect(closeGuard(rental.signed, closeReason: rental.closeReason, rules: rules).ok)
  }
}
