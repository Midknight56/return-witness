import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import ReturnWitness

@MainActor
struct ParityTests {
  @Test func workspaceUsesTheSameSchemaLocallyAndForSync() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    try #require(app.startTestWorkspace(name: "Studio"))
    let record = try #require(app.store.records["workspace/\(AppModel.workspaceId)"])
    let local = try #require(app.guards["workspace.schema.json"])
    let remote = try #require(AppModel.syncSchemas(app.guards)["workspace"])
    #expect(local.schema == remote.schema)
    #expect(local.validate(record).isEmpty)
    #expect(remote.validate(app.cloudShape(kind: "workspace", record)).isEmpty)
    var invalid = try #require(record.objectValue)
    invalid["name"] = .string("")
    #expect(!local.validate(.object(invalid)).isEmpty)
    #expect(!remote.validate(app.cloudShape(kind: "workspace", .object(invalid))).isEmpty)
  }

  @Test func everyShellFileUsesOnlyWordsTheGuardKnowsOrTheAppReads() throws {
    let guards = try Schemas.load(shared: Rig.sharedURL)
    for kind in ["workspace", "prefs", "consent", "payload_log"] {
      let guardFor = try #require(guards["\(kind).schema.json"])
      let unknown = SchemaGuard.unknownKeywords(in: guardFor.schema).filter { !$0.hasSuffix("/if") && !$0.hasSuffix("/then") }
      #expect(unknown.isEmpty, "\(kind) \(unknown)")
    }
  }
}

@MainActor
struct ParityCountTests {
  @Test func guidedPacketHasZeroSchemaIssues() throws {
    let guards = try Schemas.load(shared: Rig.sharedURL)
    let packet = try #require(guards["f5_packet.schema.json"])
    let issues = try SchemaParity.differences(PacketAnswer.self, shared: packet.schema, resolve: packet.resolve)
    #expect(issues.isEmpty, "\(issues)")
  }
}
