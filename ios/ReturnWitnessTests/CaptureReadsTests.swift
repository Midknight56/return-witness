import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import ReturnWitness

@MainActor
struct CaptureReadsTests {
  @Test(arguments: [false, true])
  func pictureUsesACheckedProposal(retry: Bool) async throws {
    let good = #"{"object":"Plate","label_text":"RIM","marks":[]}"#
    // A guided answer always has the fields, so the wrong first answer is well formed: a label the picture did not show.
    let wrong = #"{"object":"Plate","label_text":"XYZ","marks":[]}"#
    let rig = readingRig(good, retry: retry, wrong: wrong)
    defer { rig.fixture.cleanUp() }
    #expect(await rig.app.readPictureHints(#"{"label_text":"RIM","subjects":["plate"]}"#, label: "Plate")?
      .value["proposal"]?["object"]?.text == "Plate")
    checkDeviceCalls(rig, retry: retry)
  }

  @Test(arguments: [false, true])
  func noteMarksKeepTheExactQuote(retry: Bool) async throws {
    let good = #"{"marks":[{"part_label":"Plate","text":"Rim dent","kind":"dent"}]}"#
    let wrong = #"{"marks":[{"part_label":"Plate","text":"Bent rim","kind":"dent"}]}"#
    let rig = readingRig(good, retry: retry, wrong: wrong)
    defer { rig.fixture.cleanUp() }
    #expect(await rig.app.readNoteMarks("Rim dent", labels: ["Plate"])?.value["marks"]?.array?.first?["text"]?.text == "Rim dent")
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
