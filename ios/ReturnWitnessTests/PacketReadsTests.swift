import Foundation
import HybridKitTesting
import PDFKit
import ReturnWitnessLogic
import Testing
@testable import ReturnWitness

@MainActor
struct PacketReadsTests {
  private static let closing = "Thank you for renting with us."
  private static let good = #"{"body":"Thank you for renting with us."}"#

  @Test(arguments: [
    "Expected 8** items were present, but **7 were back.",
    "**Thank you for renting with us.**",
  ])
  func markedUpDraftUsesAppWords(_ draft: String) throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let (_, id) = try rentalSample(rig.app)
    let view = try #require(rig.app.rentalView(id))
    #expect(rig.app.packetSummary(view, draft: draft) == rig.app.packetSummary(view))
    #expect(rig.app.packetShareText(view, draft: draft) == rig.app.packetShareText(view, draft: nil))
  }

  @Test(arguments: [false, true])
  func packetAsksOnlyForTheClosing(retry: Bool) async throws {
    let wrong = #"{"body":"Return summary for {{SHOP}} on {{DATE}}. Expected: 900."}"#
    let rig = readingRig(Self.good, retry: retry, wrong: wrong)
    defer { rig.fixture.cleanUp() }
    let (_, id) = try rentalSample(rig.app)
    let view = try #require(rig.app.rentalView(id))
    let (answer, reason) = await rig.app.writePacket(view)
    #expect(answer?.value["body"]?.text == Self.closing)
    #expect(reason == nil)
    checkDeviceCalls(rig, retry: retry)
    let calls = try #require((rig.app.ai.backend as? FakeBackend)?.requests)
    let prompt = try closingPrompt()
    #expect(calls.first?.prompt == prompt)
    #expect(calls.allSatisfy { !$0.prompt.contains("Studio") && !$0.prompt.contains(view.kit.name) })
  }

  /// Greedy device reads write the closing with no full stop (iPhone 16 Plus, 28 Nov: 10 of 10 refused as wording).
  @Test func deviceClosingWithoutFullStopIsKept() async throws {
    let rig = Rig(steps: [.answer(#"{"body":"Thank you for renting with us"}"#, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    let (_, id) = try rentalSample(rig.app)
    let view = try #require(rig.app.rentalView(id))
    let (answer, reason) = await rig.app.writePacket(view)
    #expect(answer?.value["body"]?.text == Self.closing)
    #expect(reason == nil)
  }

  @Test(arguments: ["Camera body", "Lens cap"])
  func packetRefusesModelWordingAboutRecordedMarks(namedPart: String) async throws {
    let draft = #"{"body":"{{SHOP}} on {{DATE}}. A small scratch by the grip on the \#(namedPart)."}"#
    let rig = Rig(steps: [.answer(draft, source: .onDevice), .answer(draft, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    let (_, id) = try rentalSample(rig.app)
    let view = try #require(rig.app.rentalView(id))
    let (answer, reason) = await rig.app.writePacket(view)
    #expect(answer == nil)
    #expect(reason == .wording)
  }

  @Test func previewShareAndPDFKeepTheSummaryOrder() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let (kit, id) = try rentalSample(rig.app)
    let part = try #require(kit.parts.first)
    let confirmed = ConfirmedObservation(labelText: "", note: "", present: false, count: 0)
    let mark = MarkDraft(partId: part.partId, text: "Rim dent", kind: .dent)
    let out = CaptureDraft(confirmed: confirmed, marks: [mark])
    try #require(rig.app.saveCapture(id, phase: .out, part: part.partId, view: .front, draft: out))
    try #require(rig.app.startReturn(id))
    let back = CaptureDraft(confirmed: confirmed, skipReason: "Picture unavailable")
    try #require(rig.app.saveCapture(id, phase: .back, part: part.partId, view: .front, draft: back))
    let view = try #require(rig.app.rentalView(id))
    let summary = rig.app.packetSummary(view, draft: Self.closing)
    let lines = summary.components(separatedBy: "\n")
    let skip = try #require(lines.firstIndex(of: "\(part.label) (Back): Skipped"))
    let markLine = try #require(lines.firstIndex(where: { $0.hasSuffix(": Rim dent") }))
    #expect(skip < markLine)
    #expect(lines.last == Self.closing)
    let share = rig.app.packetShareText(view, draft: Self.closing)
    #expect(share.contains(summary))
    #expect(share.components(separatedBy: "Return summary for ").count == 2)
    let url = try #require(rig.app.packetPDF(view, draft: Self.closing))
    let pdf = try #require(PDFDocument(url: url))
    let pdfText = try #require(pdf.string)
    #expect(pdfText.contains(Self.closing))
    #expect(pdfText.components(separatedBy: "Return summary for ").count == 2)
  }

  private func closingPrompt() throws -> String {
    try String(contentsOf: Rig.sharedURL.appending(path: "prompts/f5_closing.txt"), encoding: .utf8)
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

extension PacketReadsTests {
  @Test(arguments: [false, true])
  func cloudPacketShowsCredentialWaitUntilTheSendFinishes(signedIn: Bool) async throws {
    let good = Self.good
    let (refresh, releaseRefresh) = AsyncStream<Void>.makeStream()
    let clock = FakeClock()
    let backend = FakeBackend([.fail(.appCheck), signedIn ? .fail(.appCheck) : .answer(good, source: .inCloud)]) {
      for await _ in refresh {}
    }
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(backend: backend, credentialClock: clock)
    let linker = WorkspaceLinker()
    linker.currentUID = signedIn ? "test-user" : nil
    app.linker = linker
    try #require(app.startTestWorkspace(name: "Studio"))
    enableRentalCloud(app)
    let (_, id) = try rentalSample(app)
    let view = try #require(app.rentalView(id))
    let request = try #require(app.packetRequest())
    try #require(app.recordSend(request))
    let sendId = request.id.uuidString.lowercased()
    let reading = S.t("common.reading")
    #expect(app.readingStatus(sendId: sendId) == reading)
    let run = Task { await app.writePacket(view, approved: request).answer != nil }
    let deadline = ContinuousClock.now + .seconds(1)
    while app.readingStatus(sendId: sendId) == reading, ContinuousClock.now < deadline {
      try? await Task.sleep(for: .milliseconds(5))
    }
    #expect(app.readingStatus(sendId: sendId) == (signedIn ? "Waiting for the cloud." : "Still waiting for sign in."))
    #expect(app.readingStatus(sendId: UUID().uuidString) == reading)
    releaseRefresh.finish()
    #expect(await run.value == !signedIn)
    #expect(app.readingStatus(sendId: sendId) == reading)
    #expect(clock.sleeps == [.seconds(8)])
    #expect(backend.refreshCount == 1)
    #expect(backend.requests.count == 2)
  }

  @Test func cloudPacketSendsTheLoggedClosingPrompt() async throws {
    let good = Self.good
    let rig = Rig(steps: [.answer("{}", source: .inCloud), .answer(good, source: .inCloud)])
    defer { rig.fixture.cleanUp() }
    enableRentalCloud(rig.app)
    let (_, id) = try rentalSample(rig.app)
    let view = try #require(rig.app.rentalView(id))
    let request = try #require(rig.app.packetRequest())
    let backend = try #require(rig.app.ai.backend as? FakeBackend)
    let prompt = try closingPrompt()
    #expect(request.text.hasPrefix(prompt + "\n\n"))
    #expect(!request.text.contains("Studio"))
    #expect(!request.text.contains(view.kit.name))
    #expect(!request.text.contains("counts") && !request.text.contains("missing") && !request.text.contains("marks"))
    #expect(await rig.app.writePacket(view, approved: request).answer == nil)
    #expect(backend.requests.isEmpty)
    #expect(rig.app.recordSend(request))
    #expect(await rig.app.writePacket(view, approved: request).answer?.value["body"]?.text == Self.closing)
    #expect(backend.requests.count == 2)
    #expect(backend.requests.allSatisfy { $0.prompt == request.text && $0.route.cloudModel != nil })
  }
}
