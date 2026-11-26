import Foundation
import HybridKit
import HybridKitTesting
import ReturnWitnessLogic
import Testing
import UIKit
@testable import ReturnWitness

@MainActor
struct RecordedDeviceAnswersTests {
  private static let back = "Small scratch by the grip"
  private nonisolated static let shared = try! LogicJSON(json: String(contentsOf: Bundle.main.url(
    forResource: "shared", withExtension: nil)!.appending(path: "fixtures/ai/recorded_device_answers.json"), encoding: .utf8))

  @Test(arguments: November26Answers.originalPictures + November26Answers.checkedPictures)
  func devicePictureKeepsOnlyObjectAndLabel(_ raw: String) async throws {
    try await checkDevicePicture(LogicJSON(json: raw))
  }

  @Test(arguments: shared["pictures"]!.array!)
  func sharedDevicePictureKeepsOnlyObjectAndLabel(_ raw: LogicJSON) async throws {
    try await checkDevicePicture(raw)
  }

  private func checkDevicePicture(_ raw: LogicJSON) async throws {
    let rig = readingRig(try raw.jsonText(), retry: false)
    defer { rig.fixture.cleanUp() }
    let label = try #require(raw["label_text"]?.text)
    let description = try #require(raw["object"]?.text)
    let subject = description.localizedCaseInsensitiveContains("camera") ? "camera" : "plate"
    let hints = try LogicJSON.object(["label_text": .string(label), "subjects": .array([.string(subject)])]).jsonText()
    let picture = try #require(await rig.app.readPictureHints(hints)?.value["proposal"])
    #expect(picture["object"] == raw["object"])
    #expect(picture["label_text"] == raw["label_text"])
    #expect(picture["marks"] == .array([]))
    checkDeviceCalls(rig, retry: false)
  }

  @Test(arguments: ["adult", "material"])
  func broadPictureLabelsNeverReachPromptOrPart(_ object: String) async throws {
    let rig = readingRig("""
      {"object":"\(object)","label_text":"RIM","marks":[]}
      """, retry: false)
    defer { rig.fixture.cleanUp() }
    let hints = #"{"label_text":"RIM","subjects":["adult","person","people","child","man","woman","hand","finger","material","texture","structure","object","thing","indoor","outdoor","brake rotor"]}"#
    let picture = try #require(await rig.app.readPictureHints(hints)?.value["proposal"])
    #expect(picture["object"] == .string(""))
    #expect(picture["label_text"] == .string("RIM"))
    let backend = try #require(rig.app.ai.backend as? FakeBackend)
    let prompt = try #require(backend.requests.first?.prompt)
    #expect(prompt.hasSuffix(#"{"label_text":"RIM","subjects":["brake rotor"]}"#))
  }

  @Test func pictureWithOnlyBroadLabelsLeavesThePartBlank() async {
    let rig = readingRig(#"{"object":"adult","label_text":"","marks":[]}"#, retry: false)
    defer { rig.fixture.cleanUp() }
    #expect(await rig.app.readPictureHints(#"{"label_text":"","subjects":["adult","hand","material"]}"#) == nil)
    #expect((rig.app.ai.backend as? FakeBackend)?.requests.isEmpty == true)
  }

  @Test(arguments: November26Answers.cloudPictures)
  func cloudPictureKeepsTheCheckedProposal(_ raw: String) async throws {
    let rig = Rig(steps: [.answer(raw, source: .inCloud)])
    defer { rig.fixture.cleanUp() }
    enableRentalCloud(rig.app)
    let data = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).pngData { context in
      context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
    }
    let request = try #require(rig.app.pictureRequest(FilePart(mimeType: "image/png", data: data), label: "Camera body"))
    try #require(rig.app.recordSend(request))
    let answer = try #require(await rig.app.readPictureInCloud(request))
    #expect(answer.side == .cloud)
    #expect(try answer.value["proposal"] == LogicJSON(json: raw))
  }

  @Test(arguments: November26Answers.originalCompares + November26Answers.checkedCompares)
  func compareKeepsTheChangeAndUsesDifferent(_ raw: String) async throws {
    try await checkCompare(LogicJSON(json: raw))
  }

  @Test func sharedCompareKeepsTheChangeAndUsesDifferent() async throws {
    try await checkCompare(#require(Self.shared["compare"]))
  }

  private func checkCompare(_ raw: LogicJSON) async throws {
    let rig = readingRig(try raw.jsonText(), retry: false)
    defer { rig.fixture.cleanUp() }
    let answer = try #require(await rig.app.comparePartNotes(out: "Clean. No marks.", back: Self.back))
    #expect(answer.value["same"] == .bool(false))
    #expect(answer.value["changes"]?.array?.first?["quote"]?.text == Self.back)
    #expect(answer.value["changes"]?.array?.first?["status"]?.text == "unsure")
  }

  @Test(arguments: [
    ("scratch on side", "no damage"),
    ("small scratch on lid", "lid has a small scratch"),
  ])
  func compareDropsReportedScratchesWhenBackHasNoNewDamage(out: String, back: String) async throws {
    let rig = readingRig("""
      {"same":false,"changes":[{"quote":"\(back)","kind":"scratch"}]}
      """, retry: false)
    defer { rig.fixture.cleanUp() }
    let answer = try #require(await rig.app.comparePartNotes(out: out, back: back))
    #expect(answer.value["changes"] == .array([]))
    #expect(answer.value["same"] == .bool(true))
    checkDeviceCalls(rig, retry: false)
  }

  @Test(arguments: November26Answers.originalPackets)
  func originalPacketUsesAppWords(_ raw: String) throws {
    try checkPacket(LogicJSON(json: raw), keepsClosing: false)
  }

  @Test(arguments: shared["bodies"]!.array!)
  func sharedPacketUsesAppWords(_ body: LogicJSON) throws {
    try checkPacket(.object(["body": body]), keepsClosing: false)
  }

  @Test(arguments: November26Answers.checkedPackets)
  func checkedPacketAppendsTheClosing(_ raw: String) throws {
    try checkPacket(LogicJSON(json: raw), keepsClosing: true)
  }

  private func checkPacket(_ raw: LogicJSON, keepsClosing: Bool) throws {
    let checks = try AIChecks(shared: Rig.sharedURL)
    let facts = try #require(Self.shared["facts"])
    let slots = try #require(Self.shared["slots"]).decode([String: String].self)
    let basic = "Return summary for Gear shop on Today.\nExpected: 8. Out: 8. Back: 7.\nBattery charger: 1 missing.\nMark (unsure): Small scratch by the grip"
    let result = try checks.checkF5(raw, facts: facts, slots: slots, words: S.table.table)
    if keepsClosing {
      let closing = try #require(raw["body"]?.text)
      #expect(result.source == .model)
      #expect(result.reason == nil)
      #expect(result.body == basic + "\n" + closing)
    } else {
      #expect(result.source == .builtin)
      #expect(result.reason == .wording)
      #expect(result.body == basic)
    }
  }
}
