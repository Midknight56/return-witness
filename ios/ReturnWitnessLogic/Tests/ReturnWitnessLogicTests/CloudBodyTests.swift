import ReturnWitnessLogic
import Testing

struct CloudBodyTests {
  let fields = try! Fixtures.load("tables/device_only.json", as: [String].self) + ["signature_extra", "photo", "image_data"]

  func addingPrivateFields(_ input: LogicJSON) throws -> LogicJSON {
    let fields = fields + (input.object?.keys.contains("image") == true ? [] : ["image"])
    let privateFields = Dictionary(fields.map { ($0, LogicJSON.string("local")) }, uniquingKeysWith: { first, _ in first })
    return .object(try #require(input.object).merging(privateFields) { value, _ in value })
  }

  @Test func stripsWholeKitPrivateFields() throws {
    let part = try LogicJSON(json: #"{"part_id":"plate","out":["Clean"],"back":["Small dent"]}"#)
    let input = try addingPrivateFields(.object(["parts": .array([addingPrivateFields(part)])]))
    #expect(try cloudBody(.f4, input) == .object(["parts": .array([part])]))
  }

  @Test func stripsNestedPacketPrivateFields() throws {
    let facts = try #require(try Fixtures.fixture("ai/f5_facts")["facts"])
    let counts = try addingPrivateFields(#require(facts["counts"]))
    let missing = try #require(facts["missing"]?.array).map(addingPrivateFields)
    let marks = try #require(facts["marks"]?.array).map(addingPrivateFields)
    let input = try addingPrivateFields(.object(["counts": counts, "missing": .array(missing), "marks": .array(marks)]))
    #expect(try cloudBody(.f5, input) == facts)
  }

  @Test func pictureNeedsExplicitConsent() throws {
    let expected = LogicJSON.object(["part_label": .string("Plate"), "image": .string("sample")])
    let fields = try #require(addingPrivateFields(expected).object)
    #expect(throws: LogicError.pictureConsent) { try cloudBody(.f1, .object(fields)) }
    for refusal: LogicJSON in [.bool(false), .number(1), .string("true")] {
      #expect(throws: LogicError.pictureConsent) { try cloudBody(.f1, .object(fields.merging(["consent": refusal]) { _, new in new })) }
    }
    #expect(try cloudBody(.f1, .object(fields.merging(["consent": .bool(true)]) { _, new in new })) == expected)
  }
}
