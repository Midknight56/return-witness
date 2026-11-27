import Foundation
import HybridKit
import HybridKitTesting
import Testing
import UIKit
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

  @Test(arguments: [
    (["Camera body"], "Camera body" as String?),
    (["Camera body"], nil),
    (["Camera body", "Lens"], "Camera body"),
  ])
  func captureNoteUsesTheKnownPartWhenTheDeviceLabelIsUnrecognized(labels: [String], card: String?) async throws {
    let raw = #"{"marks":[{"part_label":"Grip","text":"Small scratch","kind":"scratch"}]}"#
    let rig = readingRig(raw, retry: false)
    defer { rig.fixture.cleanUp() }
    let answer = try #require(await rig.app.readNoteMarks(
      "Small scratch by the grip", labels: labels, onScreenLabel: card
    ))
    let mark = try #require(answer.value["marks"]?.array?.first)
    #expect(mark["text"] == .string("Small scratch"))
    #expect(mark["part_label"] == .string("Camera body"))
    #expect(mark["needs_pick"] == .bool(false))
  }

  @Test func captureNoteStillAsksForAPartWithSeveralPartsAndNoCard() async throws {
    let raw = #"{"marks":[{"part_label":"Grip","text":"Small scratch","kind":"scratch"}]}"#
    let rig = readingRig(raw, retry: false)
    defer { rig.fixture.cleanUp() }
    let answer = try #require(await rig.app.readNoteMarks(
      "Small scratch by the grip", labels: ["Camera body", "Lens"]
    ))
    let mark = try #require(answer.value["marks"]?.array?.first)
    #expect(mark["text"] == .string("Small scratch"))
    #expect(mark["part_label"] == .string("Grip"))
    #expect(mark["needs_pick"] == .bool(true))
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

  @Test func deviceReadWithUnreportedSourceNeverRetriesInCloud() async throws {
    let raw = #"{"body":"Thank you for renting with us."}"#
    let rig = Rig(steps: [.answer(raw, source: .byApp), .answer(raw, source: .inCloud)])
    defer { rig.fixture.cleanUp() }
    enableRentalCloud(rig.app)
    let backend = try #require(rig.app.ai.backend as? FakeBackend)
    let model = try #require(rig.app.config.modelList(ModelLists.heavyKey).first)
    let spec = rig.app.featureSpec(.packet, mode: .onlyOnDevice, models: [model])

    _ = await rig.app.readOnDevice(spec, text: "Write a closing", generating: PacketAnswer.self) { _ in nil }
    #expect(backend.requests.map(\.route) == [.device])
  }

  @Test func aPhotoSendRequiresApprovalForTheExactAttachment() async throws {
    let raw = #"{"object":"Camera body","label_text":"","marks":[]}"#
    let rig = Rig(steps: [.answer(raw, source: .inCloud), .answer(raw, source: .inCloud)])
    defer { rig.fixture.cleanUp() }
    enableRentalCloud(rig.app)
    let backend = try #require(rig.app.ai.backend as? FakeBackend)
    func photo(_ color: UIColor) -> FilePart {
      let data = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).pngData { context in
        color.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
      }
      return FilePart(mimeType: "image/png", data: data, label: "Camera body")
    }

    let approved = try #require(rig.app.pictureRequest(photo(.black), label: "Camera body"))
    #expect(await rig.app.readPictureInCloud(approved) == nil)
    #expect(backend.requests.isEmpty)
    try #require(rig.app.recordSend(approved))
    let spec = rig.app.featureSpec(.picture, mode: .onlyInCloud, models: [approved.modelName])
    _ = try? await rig.app.readInCloud(spec, text: approved.text, files: [photo(.white)],
                                     sendId: approved.id.uuidString.lowercased(), check: { $0 })
    #expect(backend.requests.isEmpty)

    #expect(await rig.app.readPictureInCloud(approved)?.side == .cloud)
    #expect(backend.requests.map(\.files) == [approved.files])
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
