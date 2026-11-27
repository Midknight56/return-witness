import Foundation
import HybridKit
import HybridKitTesting
import PDFKit
import ReturnWitnessLogic
import Testing
@testable import ReturnWitness

@MainActor
struct PairAndQueueTests {
  @Test func pairBoardCompareAndPacketFollowKitOrder() throws {
    struct Sample: Decodable {
      let kits: Kit
      let observations: PartObservation
    }
    let source = Rig.sharedURL.appending(path: "fixtures/logic/domain_records.json")
    let sample = try JSONDecoder().decode(Sample.self, from: Data(contentsOf: source))
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    enableRentalCloud(rig.app)
    let kit = try #require(rig.app.saveKit(name: sample.kits.name, parts: sample.kits.parts, editing: nil))
    let rentalId = try #require(rig.app.openRental(kit.id, due: .now))
    try #require(rig.app.startReturn(rentalId))
    let body = kit.parts[0].partId
    let charger = kit.parts[1].partId
    let slots: [(String, ReturnWitnessLogic.View, String)] = [
      ("unknown-z", .front, "Spare handle"),
      (charger, .front, "Charger front"),
      (body, .label, "Body label"),
      ("unknown-a", .front, "Spare strap"),
      (body, .other, "Body extra view"),
      (body, .front, "Old body note"),
      (body, .front, "Latest body front"),
    ]
    let observations = slots.enumerated().map { index, slot in
      var row = sample.observations
      row.id = "observation-\(index)"
      row.rentalId = rentalId
      row.partId = slot.0
      row.view = slot.1
      row.confirmed.note = slot.2
      row.at = "2026-11-20T15:0\(index):00.000Z"
      return row
    }
    try rig.app.store.put(observations.map { ("rentals/\(rentalId)/observations", $0.id, $0) })
    let view = try #require(rig.app.rentalView(rentalId))
    let expected = ["Latest body front", "Body label", "Body extra view", "Charger front", "Spare handle", "Spare strap"]

    #expect(view.pairs.first?.partId == body)
    #expect(view.pairs.compactMap { $0.out?.confirmed.note } == expected)
    #expect(view.countedPairs.compactMap { $0.out?.confirmed.note } == expected)

    let compare = try #require(rig.app.kitCompareRequest(rentalId))
    let comparePositions = try expected.prefix(4).map { try #require(compare.text.range(of: $0)).lowerBound }
    #expect(comparePositions == comparePositions.sorted())

    let url = try #require(rig.app.packetPDF(view, draft: nil))
    let packet = try #require(PDFDocument(url: url)?.string)
    let packetPositions = try expected.map { try #require(packet.range(of: $0)).lowerBound }
    #expect(packetPositions == packetPositions.sorted())
    #expect(!packet.contains("Old body note"))
  }

  @Test func partCompareSavesTheDeviceQuoteAndNamedKind() async throws {
    // rw-compare-c02
    let raw = #"{"same":false,"changes":[{"quote":"and dent","kind":"other"}]}"#
    let rig = readingRig(raw, retry: false)
    defer { rig.fixture.cleanUp() }
    let (kit, id) = try rentalSample(rig.app)
    let part = try #require(kit.parts.first)
    let out = CaptureDraft(confirmed: .init(labelText: "", note: "scratch", present: true, count: 1))
    _ = try #require(rig.app.saveCapture(id, phase: .out, part: part.partId, view: .front, draft: out))
    try #require(rig.app.startReturn(id))
    let back = CaptureDraft(confirmed: .init(labelText: "", note: "scratch and dent", present: true, count: 1))
    _ = try #require(rig.app.saveCapture(id, phase: .back, part: part.partId, view: .front, draft: back))
    let pair = try #require(rig.app.rentalView(id)?.pairs.first { $0.partId == part.partId && $0.view == .front })
    let answer = try #require(await rig.app.comparePart(id, pair: pair))
    let mark = try #require(rig.app.rentalView(id)?.marks.first)
    #expect(mark.text == "dent")
    #expect(mark.kind == .dent)
    #expect(mark.status == .unsure)
    #expect(answer.notices.isEmpty)
  }

  @Test(arguments: [false, true])
  func partCompareOnlyKeepsQuotedChanges(retry: Bool) async {
    let good = #"{"same":false,"changes":[{"quote":"Bent rim","kind":"dent"},{"quote":"Rim dent","kind":"dent"}]}"#
    let wrong = #"{"same":false,"changes":[{"quote":"Bent rim","kind":"dent"}]}"#
    let rig = readingRig(good, retry: retry, wrong: wrong)
    defer { rig.fixture.cleanUp() }
    let answer = await rig.app.comparePartNotes(out: "Clean", back: "Rim dent")
    #expect(answer?.value["changes"]?.array?.map { $0["quote"]?.text } == ["Rim dent"])
    #expect(answer?.value["changes"]?.array?.first?["status"]?.text == "unsure")
    #expect(answer?.notices == [])
    checkDeviceCalls(rig, retry: retry)
  }

  enum Outcome: CaseIterable, Sendable { case offline, noSend, rateLimit, answer, retry }

  @Test(arguments: Outcome.allCases)
  func kitCompareRequiresItsLoggedSendAndUsesTheQueue(outcome: Outcome) async throws {
    let rig = Rig(online: false)
    defer { rig.fixture.cleanUp() }
    enableRentalCloud(rig.app)
    await rig.app.registerRentalJobs()
    let (kit, id) = try rentalSample(rig.app)
    let part = try #require(kit.parts.first)
    #expect(rig.app.startReturn(id))
    let draft = CaptureDraft(confirmed: .init(labelText: "", note: "Rim dent", present: true, count: 2))
    _ = try #require(rig.app.saveCapture(id, phase: .back, part: part.partId, view: .front, draft: draft))
    let request = try #require(rig.app.kitCompareRequest(id))
    let backend = try #require(rig.app.ai.backend as? FakeBackend)
    let good = #"{"parts":[{"part_id":"\#(part.partId)","same":false,"changes":[{"quote":"Rim dent","kind":"dent"}]}]}"#
    switch outcome {
    case .rateLimit: backend.push(.fail(.rateLimited))
    case .retry: backend.push(.answer("{}", source: .inCloud), .answer(good, source: .inCloud))
    default: backend.push(.answer(good, source: .inCloud))
    }
    #expect(!(await rig.app.queueKitCompare(id, request: request)), "a request alone is no approval")
    #expect(rig.app.recordSend(request))
    #expect(await rig.app.queueKitCompare(id, request: request))
    if outcome == .noSend {
      try rig.app.privateStore.remove("payload_log", request.id.uuidString.lowercased())
      rig.app.reload()
    }
    if outcome != .offline { rig.app.setOnline(true) }
    await rig.app.runQueue()
    let job = try #require(rig.app.jobs.first)
    #expect(job.isApproved)
    switch outcome {
    case .offline, .noSend:
      #expect(backend.requests.isEmpty)
      #expect(job.status != .done)
    case .rateLimit:
      #expect(backend.requests.count == 1)
      #expect(job.isLive)
    case .answer, .retry:
      #expect(backend.requests.count == (outcome == .retry ? 2 : 1))
      #expect(backend.requests.allSatisfy { $0.prompt == request.text })
      #expect(job.status == .done)
      #expect(rig.app.rentalView(id)?.marks.first?.text == "Rim dent")
      #expect(rig.app.kitCompareCompletion(id) == "Kit comparison finished. 1 mark added to Review marks.")
    }
  }
}
