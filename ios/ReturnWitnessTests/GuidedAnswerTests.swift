import Foundation
import FoundationModels
import HybridKit
import HybridKitTesting
import Testing
@testable import ReturnWitness

@MainActor
struct GuidedAnswerTests {
  @Test func captureAndCompareUseGuidedAnswers() async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let backend = GuidedReadBackend([
      .answer(#"{"object":"Camera body","label_text":"CAM","marks":[]}"#, source: .onDevice),
      .answer(#"{"marks":[{"part_label":"Lens","text":"lens cap missing","kind":"missing_piece"}]}"#, source: .onDevice),
      .answer(#"{"same":false,"changes":[{"quote":"new dent","kind":"dent"}]}"#, source: .onDevice),
    ])
    let app = fixture.makeApp(backend: backend)

    let picture = await app.readPictureHints(#"{"label_text":"CAM","subjects":["camera"]}"#)
    #expect(picture?.value["proposal"]?["label_text"]?.text == "CAM")
    let note = await app.readNoteMarks("lens cap missing", labels: ["Lens"])
    #expect(note?.value["marks"]?.array?.first?["kind"]?.text == "missing_piece")
    let comparison = await app.comparePartNotes(out: "clean", back: "new dent")
    #expect(comparison?.value["changes"]?.array?.first?["quote"]?.text == "new dent")
    #expect(backend.guided.requests.map(\.route) == [.device, .device, .device])
  }

  @Test(arguments: [RentalFeature.picture, .noteMarks, .comparePart])
  func textExampleMatchesTheSharedSchema(_ feature: RentalFeature) throws {
    let example = try #require(feature.deviceAnswerExample)
    let schemas = try Schemas.load(shared: AppInfo.sharedURL)
    let file = URL(fileURLWithPath: feature.schema).lastPathComponent
    let schema = try #require(schemas[file])
    #expect(try schema.validate(JSONValue(json: example)).isEmpty)
  }

  @Test func packetReadUsesAGuidedAnswer() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let backend = GuidedReadBackend([
      .answer(#"{"body":"Return summary for {{SHOP}} on {{DATE}}. Expected: 900."}"#, source: .onDevice),
      .answer(#"{"body":"Thank you for renting with us."}"#, source: .onDevice),
    ])
    let app = fixture.makeApp(backend: backend)
    #expect(app.startTestWorkspace(name: "Studio"))
    let (_, id) = try rentalSample(app)
    let view = try #require(app.rentalView(id))
    let (answer, _) = await app.writePacket(view)
    let closing = try #require(answer?.value["body"]?.text)
    #expect(closing == "Thank you for renting with us.")
    #expect(app.packetSummary(view, draft: closing) == app.packetSummary(view) + "\n" + closing)
  }
}

private struct GuidedReadBackend: ModelBackend {
  let guided: FakeBackend

  init(_ steps: [FakeBackend.Step]) { guided = FakeBackend(steps) }

  func deviceAvailability() async -> DeviceAvailability { .available }
  func refreshCredentials() async {}

  func respond(_ request: ModelRequest) async throws -> RawAnswer {
    RawAnswer(text: "```json\n[]\n```", modelVersion: AnswerSource.appleModelVersion)
  }

  func respond<T: Generable>(_ request: ModelRequest, generating type: T.Type) async throws -> (T, RawAnswer) {
    try await guided.respond(request, generating: type)
  }
}
