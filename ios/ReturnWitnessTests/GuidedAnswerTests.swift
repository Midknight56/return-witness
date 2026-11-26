import Foundation
import FoundationModels
import HybridKit
import HybridKitTesting
import ReturnWitnessLogic
import Testing
@testable import ReturnWitness

@MainActor
struct GuidedAnswerTests {
  private func checks() throws -> AIChecks { try AIChecks(shared: AppInfo.sharedURL) }

  /// The guided answers fill the app's own schemas, so the checks keep them.
  @Test func guidedNoteMarksMatchTheSchema() throws {
    let answer = NoteMarksAnswer(marks: [NoteMarkAnswer(part_label: "Camera body", text: "scratch on the lens hood", kind: .scratch)])
    let json = try #require(AppModel.answerJSON(answer.generatedContent.jsonString, arrayKey: "marks"))
    #expect(try checks().checkF2(json, note: "scratch on the lens hood, small dent on one tripod leg", labels: ["Camera body"])?["marks"]?.array?.count == 1)
  }

  @Test func guidedComparePartMatchesTheSchema() throws {
    let answer = ComparePartAnswer(same: false, changes: [ChangeAnswer(quote: "new dent", kind: .dent)])
    let json = try #require(AppModel.answerJSON(answer.generatedContent.jsonString))
    #expect(try checks().checkF3(json, back: "new dent on the lid") != nil)
  }

  @Test func pictureReadUsesAGuidedAnswer() async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let backend = GuidedReadBackend([
      .answer(#"{"object":"Plate","label_text":"HALO","marks":[]}"#, source: .onDevice),
      .answer(#"{"object":"Plate","label_text":"RIM","marks":[]}"#, source: .onDevice),
    ])
    let app = fixture.makeApp(backend: backend)
    let answer = await app.readPictureHints(#"{"label_text":"RIM","subjects":["plate"]}"#)
    #expect(answer?.value["proposal"]?["label_text"]?.text == "RIM")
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
