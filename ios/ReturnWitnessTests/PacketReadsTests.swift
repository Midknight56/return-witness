import HybridKitTesting
import ReturnWitnessLogic
import Testing
@testable import ReturnWitness

@MainActor
struct PacketReadsTests {
  @Test func packetSummaryDropsUnmatchedBoldMarks() throws {
    let rig = Rig(steps: [])
    defer { rig.fixture.cleanUp() }
    let (_, id) = try rentalSample(rig.app)
    let view = try #require(rig.app.rentalView(id))
    let draft = "Expected 8** items were present, but **7 were back."
    let clean = "Expected 8 items were present, but 7 were back."
    #expect(rig.app.packetSummary(view, draft: draft) == clean)
    #expect(rig.app.packetShareText(view, draft: draft).contains(clean))
  }

  @Test func packetAndPrintRemoveBoldMarksBeforeMakingPlainAnswer() throws {
    let rig = Rig(steps: [])
    defer { rig.fixture.cleanUp() }
    let (_, id) = try rentalSample(rig.app)
    let view = try #require(rig.app.rentalView(id))
    let draft = "The return included **8** items expected. **7** items were returned. **1** Battery charger was missing. A **small scratch by the grip** was noted, status uncertain. The return was processed on {{DATE}} at {{SHOP}}."
    let clean = "The return included 8 items expected. 7 items were returned. 1 Battery charger was missing. A small scratch by the grip was noted, status uncertain. The return was processed on {{DATE}} at {{SHOP}}."
    #expect(rig.app.packetSummary(view, draft: draft).contains(clean))
    #expect(rig.app.packetShareText(view, draft: draft).contains(clean))
  }

  @Test(arguments: [false, true])
  func packetUsesOnlyGroundedFactsAndFillsSlotsLocally(retry: Bool) async throws {
    let good = #"{"body":"Return summary for {{SHOP}} on {{DATE}}. Expected: 2."}"#
    let wrong = #"{"body":"Return summary for {{SHOP}} on {{DATE}}. Expected: 900."}"#
    let rig = readingRig(good, retry: retry, wrong: wrong)
    defer { rig.fixture.cleanUp() }
    let (_, id) = try rentalSample(rig.app)
    let view = try #require(rig.app.rentalView(id))
    let (answer, _) = await rig.app.writePacket(view)
    #expect(answer?.value["body"]?.text?.contains("Studio") == true)
    checkDeviceCalls(rig, retry: retry)
  }

  @Test(arguments: ["Camera body", "Lens cap"])
  func packetChecksWhichPartOwnsAMark(namedPart: String) async throws {
    let draft = #"{"body":"{{SHOP}} on {{DATE}}. A small scratch by the grip on the \#(namedPart)."}"#
    let rig = Rig(steps: [.answer(draft, source: .onDevice), .answer(draft, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    let starter = try #require(rig.app.starterKits.first)
    let kit = try #require(rig.app.saveKit(name: starter.name, parts: starter.parts, editing: nil))
    let id = try #require(rig.app.openRental(kit.id, due: .now))
    try #require(rig.app.startReturn(id))
    for part in kit.parts {
      let marks = part.label == "Camera body"
        ? [MarkDraft(partId: part.partId, text: "Small scratch by the grip", kind: .scratch)] : []
      let confirmed = ConfirmedObservation(labelText: "", note: marks.first?.text ?? "", present: true, count: part.qty)
      let capture = CaptureDraft(confirmed: confirmed, marks: marks)
      try #require(rig.app.saveCapture(id, phase: .back, part: part.partId, view: .front, draft: capture))
    }
    let view = try #require(rig.app.rentalView(id))
    try #require(view.counts.missing.isEmpty)
    let (answer, reason) = await rig.app.writePacket(view)
    if namedPart == "Camera body" {
      #expect(answer?.value["body"]?.text?.contains(namedPart) == true)
      #expect(reason == nil)
    } else {
      #expect(answer == nil)
      #expect(reason == .wording)
    }
  }
}

extension PacketReadsTests {
  @Test func cloudPacketUsesItsLoggedFactsAndFillsTheShopLocally() async throws {
    let good = #"{"body":"Return summary for {{SHOP}} on {{DATE}}. Expected: 2."}"#
    let rig = Rig(steps: [.answer("{}", source: .inCloud), .answer(good, source: .inCloud)])
    defer { rig.fixture.cleanUp() }
    enableRentalCloud(rig.app)
    let (_, id) = try rentalSample(rig.app)
    let view = try #require(rig.app.rentalView(id))
    let request = try #require(rig.app.packetRequest(view))
    let backend = try #require(rig.app.ai.backend as? FakeBackend)
    #expect(!request.text.contains("Studio"))
    #expect(await rig.app.writePacket(view, approved: request).answer == nil)
    #expect(backend.requests.isEmpty)
    #expect(rig.app.recordSend(request))
    #expect(await rig.app.writePacket(view, approved: request).answer?.value["body"]?.text?.contains("Studio") == true)
    #expect(backend.requests.count == 2)
    #expect(backend.requests.allSatisfy { $0.prompt == request.text && $0.route.cloudModel != nil })
  }
}
