import Foundation
import HybridKit
import HybridKitTesting
import ReturnWitnessLogic
import Testing
@testable import ReturnWitness

@MainActor
struct PairAndQueueTests {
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
    }
  }
}
