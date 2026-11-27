import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import ReturnWitness

@MainActor
struct CaptureReadsTests {
  @Test func captureNoteOffersTheDeviceQuoteAndNamedKind() async throws {
    let raw = #"{"marks":[{"part_label":"Ring","text":"AND Dented rim","kind":"other"}]}"#
    let rig = readingRig(raw, retry: false)
    defer { rig.fixture.cleanUp() }
    let answer = try #require(await rig.app.readNoteMarks(
      "Ring has a scratch AND Dented rim", labels: ["Ring"], onScreenLabel: "Ring"
    ))
    let mark = try #require(answer.value["marks"]?.array?.first)
    #expect(mark["text"] == .string("Dented rim"))
    #expect(mark["kind"] == .string("dent"))
    #expect(mark["needs_pick"] == .bool(false))
    #expect(answer.notices.isEmpty)
  }

  @Test(arguments: [false, true])
  func pictureUsesACheckedProposal(retry: Bool) async throws {
    let good = #"{"object":"Plate","label_text":"RIM","marks":[]}"#
    // A well-formed answer can still give a label the picture did not show.
    let wrong = #"{"object":"Plate","label_text":"XYZ","marks":[]}"#
    let rig = readingRig(good, retry: retry, wrong: wrong)
    defer { rig.fixture.cleanUp() }
    #expect(await rig.app.readPictureHints(#"{"label_text":"RIM","subjects":["plate"]}"#)?
      .value["proposal"]?["object"]?.text == "Plate")
    checkDeviceCalls(rig, retry: retry)
    let backend = try #require(rig.app.ai.backend as? FakeBackend)
    let prompt = try String(contentsOf: Rig.sharedURL.appending(path: "prompts/f1_device_picture.txt"), encoding: .utf8)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    #expect(backend.requests.first?.prompt.hasPrefix(prompt + "\n\n") == true)
    #expect(backend.requests.first?.prompt.contains("part_label") == false)
  }

  @Test(arguments: [false, true])
  func noteMarksKeepTheExactQuote(retry: Bool) async throws {
    let good = #"{"marks":[{"part_label":"Plate","text":"Bent rim","kind":"dent"},{"part_label":"Plate","text":"Rim dent","kind":"dent"}]}"#
    let wrong = #"{"marks":[{"part_label":"Plate","text":"Bent rim","kind":"dent"}]}"#
    let rig = readingRig(good, retry: retry, wrong: wrong)
    defer { rig.fixture.cleanUp() }
    let answer = await rig.app.readNoteMarks("Rim dent", labels: ["Plate"])
    #expect(answer?.value["marks"]?.array?.map { $0["text"]?.text } == ["Rim dent"])
    #expect(answer?.notices == [])
    checkDeviceCalls(rig, retry: retry)
  }

  @Test func unavailableDeviceDoesNotSendNoteMarksToCloud() async {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    enableRentalCloud(rig.app)
    (rig.app.ai.backend as? FakeBackend)?.setAvailability(.deviceNotEligible)
    #expect(await rig.app.readNoteMarks("Rim dent", labels: ["Plate"]) == nil)
    #expect((rig.app.ai.backend as? FakeBackend)?.requests.isEmpty == true)
  }
}

@MainActor
func readingRig(_ good: String, retry: Bool, wrong: String = "{}") -> Rig {
  let steps: [FakeBackend.Step] = (retry ? [.answer(wrong, source: .onDevice)] : []) + [.answer(good, source: .onDevice)]
  let rig = Rig(steps: steps)
  enableRentalCloud(rig.app)
  return rig
}

@MainActor
func checkDeviceCalls(_ rig: Rig, retry: Bool) {
  let calls = (rig.app.ai.backend as? FakeBackend)?.requests ?? []
  #expect(calls.count == (retry ? 2 : 1))
  #expect(calls.allSatisfy { $0.route == .device })
}

@MainActor
func enableRentalCloud(_ app: AppModel) {
  app.answerEligibility(adult: true, country: "CA")
  app.remoteFresh = true
  app.setCloudHelp(true)
}
