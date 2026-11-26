import Foundation
import HybridKit
import HybridKitTesting
import ReturnWitnessLogic
import Testing
import UIKit
@testable import ReturnWitness

@MainActor
struct SweepReadTests {
  @Test func deviceNoteMarksUseNamedPartsAndAllowOneWrongLetter() async throws {
    let cases = try #require(try fixture("sweep_checks")["notes"]?.array)
    for row in cases {
      let note = try #require(row["note"]?.text)
      let raw = try LogicJSON.object(["marks": try #require(row["marks"])]).jsonText()
      let rig = readingRig(raw, retry: false)
      defer { rig.fixture.cleanUp() }
      let result = await rig.app.readNoteMarks(note, labels: ["Camera body", "Lens", "Tripod", "Bag"])
      #expect(result?.value["marks"]?.array?.compactMap { $0["needs_pick"] } == row["picks"]?.array, "\(note)")
    }
  }

  @Test func deviceNoteMarksDropNoDamageButKeepTheMixedNote() async throws {
    let cases = try #require(try fixture("note_mark_recount")["cases"]?.array)
    for row in cases {
      let note = try #require(row["note"]?.text)
      let labels = try #require(row["parts"]).decode([String].self)
      let recorded = try #require(row["after"]?.text)
      let raw = try #require(AppModel.answerJSON(recorded))
      let rig = readingRig(try raw.jsonText(), retry: false)
      defer { rig.fixture.cleanUp() }
      let result = await rig.app.readNoteMarks(note, labels: labels)
      let expected = note.hasPrefix("No damage") ? [] : ["small dent"]
      #expect(result?.value["marks"]?.array?.compactMap { $0["text"]?.text } == expected)
      checkDeviceCalls(rig, retry: false)
    }
  }

  @Test(arguments: ["none", "n/a"])
  func devicePictureTreatsPlaceholderAsAnEmptyLabel(label: String) async throws {
    let rig = readingRig(#"{"object":"Camera body","label_text":"\#(label)","marks":[]}"#, retry: false)
    defer { rig.fixture.cleanUp() }
    let answer = await rig.app.readPictureHints(#"{"label_text":"","subjects":["camera"]}"#)
    #expect(answer?.value["proposal"]?["label_text"] == .string(""))
    checkDeviceCalls(rig, retry: false)
  }

  @Test func unavailableCaptureDoesNotAttemptEitherLocalRead() async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = unavailableApp(fixture)
    #expect(await app.readPictureHints(#"{"label_text":"","subjects":["camera"]}"#) == nil)
    #expect(await app.readNoteMarks("Dent on camera", labels: ["Camera"]) == nil)
    let attempts = await app.ai.ledger.store.entries()
    #expect(attempts.isEmpty)
    #expect(app.pictureReadUnavailable(label: "Camera"))
    let photo = FilePart(mimeType: "image/png", data: Data([0]))
    #expect(!(await app.readPicture(photo, label: "Camera")).attempted)
  }

  @Test func aFailedPictureReadReportsThatItWasAttempted() async {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let photo = FilePart(mimeType: "image/png", data: Data([0]))
    let result = await rig.app.readPicture(photo, label: "Camera")
    #expect(result.answer == nil)
    #expect(result.attempted)
    #expect(!rig.app.pictureReadUnavailable(label: "Camera"))
  }

  @Test func unavailablePairDoesNotAttemptThePartRead() async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = unavailableApp(fixture)
    #expect(await app.comparePartNotes(out: "Clean", back: "Dent on camera") == nil)
    let attempts = await app.ai.ledger.store.entries()
    #expect(attempts.isEmpty)
  }

  @Test func unavailablePacketReturnsNoReadRefusal() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = unavailableApp(fixture)
    let (_, id) = try rentalSample(app)
    let view = try #require(app.rentalView(id))
    let (answer, reason) = await app.writePacket(view)
    #expect(answer == nil)
    #expect(reason == nil)
    #expect(app.packetReadUnavailable)
    let closing = "Collected this morning."
    #expect(app.packetSummary(view, closing: closing).hasSuffix("\n" + closing))
    #expect(app.packetShareText(view, draft: nil, closing: closing).contains(closing))
  }

  @Test func missingDevicePictureKeepsTheApprovedCloudPath() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let backend = FakeBackend([.answer(#"{"object":"Camera body","label_text":"none","marks":[]}"#, source: .inCloud)],
                              availability: .deviceNotEligible)
    let app = unavailableApp(fixture, backend: backend)
    enableRentalCloud(app)
    #expect(!app.pictureReadUnavailable(label: "Camera body"))
    let data = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).pngData { context in
      context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
    }
    let request = try #require(app.pictureRequest(FilePart(mimeType: "image/png", data: data), label: "Camera body"))
    #expect(await app.readPictureInCloud(request) == nil)
    #expect(backend.requests.isEmpty)
    try #require(app.recordSend(request))
    let answer = await app.readPictureInCloud(request)
    #expect(answer?.side == .cloud)
    #expect(answer?.value["proposal"]?["label_text"] == .string(""))
  }

  @Test func missingDevicePacketKeepsTheApprovedCloudPath() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let closing = "Thank you for renting with us."
    let backend = FakeBackend([.answer(#"{"body":"\#(closing)"}"#, source: .inCloud)], availability: .deviceNotEligible)
    let app = unavailableApp(fixture, backend: backend)
    enableRentalCloud(app)
    #expect(!app.packetReadUnavailable)
    let (_, id) = try rentalSample(app)
    let view = try #require(app.rentalView(id))
    let request = try #require(app.packetRequest())
    #expect(await app.writePacket(view, approved: request).answer == nil)
    #expect(backend.requests.isEmpty)
    try #require(app.recordSend(request))
    #expect(await app.writePacket(view, approved: request).answer?.value["body"]?.text == closing)
  }

  @Test func missingDeviceKitCompareAcceptsAFilteredCloudAnswerAfterApproval() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let backend = FakeBackend(availability: .deviceNotEligible)
    let app = unavailableApp(fixture, backend: backend)
    enableRentalCloud(app)
    await app.registerRentalJobs()
    let (kit, id) = try rentalSample(app)
    let part = try #require(kit.parts.first)
    let out = CaptureDraft(confirmed: .init(labelText: "", note: "Dent on rim", present: true, count: 2))
    let back = CaptureDraft(confirmed: .init(labelText: "", note: "Dent on rim, strap torn", present: true, count: 2))
    try #require(app.saveCapture(id, phase: .out, part: part.partId, view: .front, draft: out))
    try #require(app.startReturn(id))
    try #require(app.saveCapture(id, phase: .back, part: part.partId, view: .front, draft: back))
    let request = try #require(app.kitCompareRequest(id))
    #expect(!app.pairReadUnavailable(id))
    app.setOnline(false)
    #expect(app.pairReadUnavailable(id))
    app.setOnline(true)
    backend.push(.answer(#"{"parts":[{"part_id":"\#(part.partId)","same":false,"changes":[{"quote":"Dent on rim","kind":"dent"},{"quote":"strap torn","kind":"other"}]}]}"#, source: .inCloud))
    #expect(!(await app.queueKitCompare(id, request: request)))
    #expect(backend.requests.isEmpty)
    try #require(app.recordSend(request))
    try #require(await app.queueKitCompare(id, request: request))
    await app.runQueue()
    #expect(app.jobs.first?.status == .done)
    #expect(app.rentalView(id)?.marks.map(\.text) == ["strap torn"])
    #expect(backend.requests.count == 1)
  }

  private func fixture(_ file: String) throws -> LogicJSON {
    try LogicJSON(json: String(contentsOf: Rig.sharedURL.appending(path: "fixtures/ai/\(file).json"), encoding: .utf8))
  }

  private func unavailableApp(_ fixture: WorkspaceFixture, backend: FakeBackend = FakeBackend(availability: .deviceNotEligible)) -> AppModel {
    let app = fixture.makeApp(backend: backend)
    #expect(app.startTestWorkspace(name: "Studio"))
    return app
  }
}
