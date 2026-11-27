import Foundation
import FoundationModels
import HybridKit
import HybridKitTesting
import ReturnWitnessLogic
import Testing
import UIKit
@testable import ReturnWitness

@MainActor
struct DeviceRepairReplayTests {
  private final class FixtureBundle: NSObject {}

  // These recordings are text replies. Decline guided decoding before consuming the recording.
  private struct RecordedBackend: ModelBackend {
    let text: FakeBackend

    init(reply: String) { text = FakeBackend([.answer(reply, source: .onDevice)]) }

    var knownAvailability: DeviceAvailability? { .available }
    func deviceAvailability() async -> DeviceAvailability { .available }
    func refreshCredentials() async {}
    func respond(_ request: ModelRequest) async throws -> RawAnswer {
      #expect(request.route == .device)
      return try await text.respond(request)
    }
    func respond<T: Generable>(_ request: ModelRequest, generating type: T.Type) async throws -> (T, RawAnswer) {
      throw HybridError(.badOutput)
    }
  }

  private func replay(_ raw: String) -> (fixture: WorkspaceFixture, app: AppModel, backend: RecordedBackend) {
    let fixture = WorkspaceFixture()
    let backend = RecordedBackend(reply: raw)
    let app = fixture.makeApp(backend: backend)
    #expect(app.startTestWorkspace(name: "Studio"))
    enableRentalCloud(app)
    return (fixture, app, backend)
  }

  private func rows(_ url: URL, key: String? = nil) throws -> [LogicJSON] {
    let root = try LogicJSON(json: String(contentsOf: url, encoding: .utf8))
    return try #require((key.flatMap { root[$0] } ?? root).array)
  }

  @Test(arguments: [["Camera body"], ["Camera body", "Lens"]])
  func phoneMarksWithoutKindsAskWhenSeveralPartsArePossible(labels: [String]) async {
    let raw = #"{"marks":[{"part_label":"Camera body","text":"bag zipper broken"},{"part_label":"Lens","text":"lens cap missing"}]}"#
    let rig = replay(raw)
    defer { rig.fixture.cleanUp() }

    let answer = await rig.app.readNoteMarks("bag zipper broken, lens cap missing", labels: labels)
    let marks = answer?.value["marks"]?.array
    #expect(marks?.map { $0["text"]?.text } == ["bag zipper broken", "lens cap missing"])
    #expect(marks?.map { $0["kind"]?.text } == ["other", "other"])
    let needsPick = labels.count > 1
    #expect(marks?.map { $0["needs_pick"] } == [.bool(needsPick), .bool(needsPick)])
    #expect(marks?.map { $0["part_label"]?.text } == ["Camera body", needsPick ? "Lens" : "Camera body"])
    #expect(answer?.notices == [])
  }

  @Test func kitRecordedPictureKeepsItsLabelAndDropsTheExtraBox() async throws {
    let row = try kitRecordings().first { $0["schema"]?.text == "return-witness/ai/f1_picture.schema.json" }
    let recording = try #require(row)
    let raw = try #require(recording["raw"])
    let expected = try #require(recording["value"])
    let label = try #require(expected["label_text"]?.text)
    let rig = replay(try raw.jsonText())
    defer { rig.fixture.cleanUp() }
    let answer = await rig.app.readPictureHints(#"{"label_text":"\#(label)","subjects":["lens"]}"#)
    #expect(answer?.value["proposal"] == expected)
    #expect(answer?.notices == [])
  }

  private func kitRecordings() throws -> [LogicJSON] {
    let url = try #require(Bundle(for: FixtureBundle.self).url(forResource: "phone-answers", withExtension: "json"))
    return try rows(url).filter { $0["schema"]?.text?.hasPrefix("return-witness/") == true }
  }

  @Test func kitRecordedMarksKeepTheValidMarkAndNameTheDrop() async throws {
    let recordings = try kitRecordings()
    try #require(recordings.count == 2)
    let row = try #require(recordings.first { $0["schema"]?.text == "return-witness/ai/f2_note_marks.schema.json" })
    let raw = try #require(row["raw"])
    let expected = try #require(row["value"])
    let rig = replay(try raw.jsonText())
    defer { rig.fixture.cleanUp() }
    let answer = await rig.app.readNoteMarks("bag zipper broken, lens cap missing", labels: ["Bag", "Lens"])
    #expect(answer?.value["marks"]?.array?.map { $0["text"] } == expected["marks"]?.array?.map { $0["text"] })
    #expect(answer?.notices == ["Left out: zipper broken"])
    #expect(rig.backend.text.requests.map(\.route) == [.device])
  }

  @Test func sharedSweepKeepsGoodFieldsAndNamesDroppedRows() async throws {
    let fixtures = try rows(Rig.sharedURL.appending(path: "fixtures/ai/device_sweep.json"), key: "cases")
    try #require(fixtures.count == 8)
    for row in fixtures {
      let id = try #require(row["id"]?.text)
      let raw = try #require(row["raw"]?.text)
      let args = try #require(row["args"])
      let rig = replay(raw)
      defer { rig.fixture.cleanUp() }
      switch row["read"]?.text {
      case "picture":
        let label = try #require(AppModel.answerJSON(raw)?["label_text"]?.text)
        let answer = await rig.app.readPictureHints(#"{"label_text":"\#(label)","subjects":["equipment"]}"#)
        #expect(answer?.value["proposal"]?["label_text"] == .string(label), "\(id)")
        #expect(answer?.value["proposal"]?["marks"] == .array([]), "\(id)")
      case "notemarks":
        let answer = await rig.app.readNoteMarks(try #require(args["note"]?.text),
                                                  labels: try #require(args["parts"]).decode([String].self))
        #expect(answer?.value["marks"]?.array?.map { $0["text"]?.text } == ["lens cap missing"], "\(id)")
        #expect(answer?.notices == ["Left out: zipper broken"], "\(id)")
      case "compare":
        let answer = await rig.app.comparePartNotes(out: try #require(args["out"]?.text), back: try #require(args["back"]?.text))
        let quotes = try #require(AppModel.answerJSON(raw)?["changes"]?.array).compactMap { $0["quote"]?.text }
        #expect(answer?.value["same"] == .bool(false), "\(id)")
        #expect(answer?.value["changes"] == .array([]), "\(id)")
        #expect(answer?.notices == quotes.map { "Left out: " + $0 }, "\(id)")
      default:
        Issue.record("Unexpected read for \(id)")
      }
      #expect(rig.backend.text.requests.map(\.route) == [.device])
    }
  }

  @Test(arguments: [
    #"{"object":"camera lens","label_text":5,"marks":[]}"#,
    #"{"object":"camera lens","marks":[]}"#,
  ])
  func blankPictureLabelAsksForTheField(raw: String) async {
    let rig = replay(raw)
    defer { rig.fixture.cleanUp() }
    let answer = await rig.app.readPictureHints(#"{"label_text":"CAM","subjects":["lens"]}"#)
    #expect(answer?.value["proposal"]?["object"] == .string("camera lens"))
    #expect(answer?.value["proposal"]?["label_text"] == .string(""))
    #expect(answer?.blankLabel == true)
    #expect(answer?.notices == ["Check the required fields."])
  }

  @Test func repairedComparisonStillChecksQuotesAndLeavesSameBlank() async {
    let raw = #"{"same":"unsure","changes":[{"quote":"new dent","kind":"dent"},{"quote":"made up","kind":"dirt"}]}"#
    let rig = replay(raw)
    defer { rig.fixture.cleanUp() }
    let answer = await rig.app.comparePartNotes(out: "clean", back: "a new dent")
    #expect(answer?.value["same"] == .null)
    #expect(answer?.value["changes"]?.array?.map { $0["quote"]?.text } == ["new dent"])
    #expect(answer?.notices == ["Check the required fields.", "Left out: made up"])
  }

  @Test func repairedMarksStillCheckQuotesAndNameTheLostRow() async {
    let raw = #"{"extra":true,"marks":[{"part_label":"Bag","text":"invented","kind":"dent"}]}"#
    let rig = replay(raw)
    defer { rig.fixture.cleanUp() }
    let answer = await rig.app.readNoteMarks("bag zipper broken", labels: ["Bag"])
    #expect(answer?.value["marks"] == .array([]))
    #expect(answer?.notices == ["Left out: invented"])
  }

  @Test func noDamageQuoteStaysQuietWhenRepairDropsIt() async {
    let raw = #"{"marks":[{"part_label":"Bag","text":"No damage","kind":"none"}]}"#
    let rig = replay(raw)
    defer { rig.fixture.cleanUp() }
    let answer = await rig.app.readNoteMarks("No damage to the bag. No damage.", labels: ["Bag"])
    #expect(answer?.value["marks"] == .array([]))
    #expect(answer?.notices == [])
  }

  @Test func aFencedListWithProseKeepsTheValidMarkAndNamesAnUnnamedEntry() async {
    let raw = "Marks:\n```json\n[42, {\"part_label\":\"Lens\",\"text\":\"cap missing\",\"kind\":\"missing_piece\"}]\n```"
    let rig = replay(raw)
    defer { rig.fixture.cleanUp() }
    let answer = await rig.app.readNoteMarks("Lens cap missing", labels: ["Lens"])
    #expect(answer?.value["marks"]?.array?.first?["text"] == .string("cap missing"))
    #expect(answer?.notices == ["Left out: entry 1"])
  }

  @Test func aNormalAnswerDoesNotNameTheRestatedChange() async {
    let raw = #"{"same":false,"changes":[{"quote":"lid has a small scratch","kind":"scratch"}]}"#
    let rig = replay(raw)
    defer { rig.fixture.cleanUp() }
    let answer = await rig.app.comparePartNotes(out: "small scratch on lid", back: "lid has a small scratch")
    #expect(answer?.value["changes"] == .array([]))
    #expect(answer?.notices == [])
  }

  @Test func cloudPictureRemainsStrict() async throws {
    let raw = #"{"object":"camera lens","label_text":"CAM","marks":[],"box_2d":[1,2,3,4]}"#
    let rig = Rig(steps: [.answer(raw, source: .inCloud), .answer(raw, source: .inCloud)])
    defer { rig.fixture.cleanUp() }
    enableRentalCloud(rig.app)
    let data = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).pngData { _ in }
    let request = try #require(rig.app.pictureRequest(FilePart(mimeType: "image/png", data: data), label: "Lens"))
    try #require(rig.app.recordSend(request))
    #expect(await rig.app.readPictureInCloud(request) == nil)
  }

  @Test func repairIsEnabledOnlyForTheThreeDeviceReads() {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let enabled = RentalFeature.allCases.filter { rig.app.featureSpec($0).deviceSalvage }
    #expect(enabled == [.picture, .noteMarks, .comparePart])
  }
}
