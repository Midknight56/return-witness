import ReturnWitnessLogic
import Testing

struct DomainTablesTests {
  @Test func collectionsMatchSharedSchemasAndRejectUnsafeConfigurations() throws {
    let table = try Fixtures.json("tables/collections.domain.json")
    let privateFields = try Fixtures.json("tables/device_only.json")
    let checked = try checkCollectionsTable(table, privateFields: privateFields)
    #expect(checked.count == table.object?.count)
    for config in checked.values {
      #expect(try Fixtures.json("schemas/\(config.schema)")["$id"]?.text == config.schema)
    }
    let unsafe = [
      #"{"jobs":{"schema":"kit.schema.json"}}"#,
      #"{"workspace":{"schema":"kit.schema.json"}}"#,
      #"{"Things":{"schema":"kit.schema.json"}}"#,
      #"{"marks":{"schema":"mark.schema.json","parent":["things"]}}"#,
      #"{"rentals":{"schema":"rental.schema.json","derived":["renter_name"]}}"#,
    ]
    for json in unsafe {
      let input = try LogicJSON(json: json)
      #expect(throws: LogicError.self) { try checkCollectionsTable(input, privateFields: privateFields) }
    }
    #expect(isRecordId("workspace_ABC"))
    #expect(!isRecordId("workspace_ABC\n"))
  }

  @Test func mergesSharedTablesAndKeepsSchemaReferences() throws {
    let shell: [String: String] = try Fixtures.load("tables/strings.en.json")
    let domain = try Fixtures.words()
    let merged = try joinTables(shell, domain)
    #expect(merged.count == shell.count + domain.count)
    #expect(throws: LogicError.self) { try joinTables(["duplicate": ""], ["duplicate": ""]) }
    for card: TourCard in [.first, .second, .third] {
      let copy = pickTourCopy(shell: shell, app: domain, card: card)
      #expect(copy.title == domain["app.tour.\(card.rawValue).title"])
      #expect(copy.line == domain["app.tour.\(card.rawValue).line"])
    }
    let shellSchema = try Fixtures.json("schemas/workspace.schema.json")
    let fields = try Fixtures.json("schemas/workspace_fields.schema.json")
    let workspace = try joinWorkspaceSchemas(shellSchema, fields)
    #expect(workspace["additionalProperties"] == .bool(false))
    for key in try #require(fields["properties"]?.object).keys {
      #expect(workspace["properties"]?[key]?["$ref"]?.text == "workspace_fields.schema.json#/properties/\(key)")
    }
  }
}
