import Foundation
import ReturnWitnessLogic
import Testing
@testable import ReturnWitness

@MainActor
struct SkipTests {
  private let reason = "No access to the case"
  private let counted = CaptureDraft(confirmed: .init(labelText: "", note: "", present: true, count: 1))

  @Test func countsKeepTheEarlierCountedView() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let (part, id) = try rental(rig.app)
    for phase in Phase.allCases {
      if phase == .back { try #require(rig.app.startReturn(id)) }
      _ = try #require(rig.app.saveCapture(id, phase: phase, part: part.partId, view: .front, draft: counted))
      _ = try seedSkip(rig.app, id, phase: phase, part: part, angle: .label)
    }
    let view = try #require(rig.app.rentalView(id))
    #expect(view.counts.counts == Counts(expected: 2, out: 1, back: 1))
    #expect(view.counts.missing.first?.missing == 1)
  }

  @Test func missingOmitsASkippedReturn() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let (part, id) = try rental(rig.app)
    try #require(rig.app.startReturn(id))
    _ = try seedSkip(rig.app, id, phase: .back, part: part)
    let view = try #require(rig.app.rentalView(id))
    #expect(view.counts.missing.isEmpty)
    #expect(view.count(for: part.partId, phase: .back) == nil)
    #expect(view.skippedLines == [skippedLine(part, phase: .back)])
  }

  @Test func pairBoardPrintShowsSkippedWordsWithoutCountOrReason() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let (part, id) = try rental(rig.app)
    _ = try seedSkip(rig.app, id, phase: .out, part: part)
    let view = try #require(rig.app.rentalView(id))
    let html = rig.app.pairDocument(view, pairs: view.pairs)
    #expect(html.contains("<p>\(S.t("capture.skipped"))</p>"))
    #expect(!html.contains("\(S.t("capture.absent")) 0"))
    #expect(!html.contains(reason))
  }

  @Test func nextDefaultCountUsesTheLastCountedView() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let (part, id) = try rental(rig.app)
    _ = try #require(rig.app.saveCapture(id, phase: .out, part: part.partId, view: .front, draft: counted))
    _ = try seedSkip(rig.app, id, phase: .out, part: part, angle: .label)
    let view = try #require(rig.app.rentalView(id))
    #expect(view.count(for: part.partId, phase: .out) == 1)
  }

  @Test func packetIncludesLocalizedSkipLines() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let (part, id) = try rental(rig.app)
    _ = try seedSkip(rig.app, id, phase: .out, part: part)
    try #require(rig.app.startReturn(id))
    _ = try seedSkip(rig.app, id, phase: .back, part: part)
    let view = try #require(rig.app.rentalView(id))
    let packet = rig.app.packetSummary(view)
    for phase in Phase.allCases {
      #expect(packet.contains(skippedLine(part, phase: phase)))
      #expect(rig.app.packetSummary(view, draft: "Draft").contains(skippedLine(part, phase: phase)))
    }
    #expect(!packet.contains(reason))
    #expect(!packet.contains("Missing:"))
  }

  @Test func skipThenRealCaptureWritesAndClearsStaffRevisions() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let (part, id) = try rental(rig.app)
    try #require(rig.app.startReturn(id))
    let skip = CaptureDraft(confirmed: .init(labelText: "", note: "\(S.t("capture.skipped")): \(reason)", present: false, count: 0),
                            skipReason: reason)
    let first = try #require(rig.app.saveCapture(id, phase: .back, part: part.partId, view: .front, draft: skip))
    #expect(first.confirmed.count == 0)
    _ = try #require(rig.app.saveCapture(id, phase: .back, part: part.partId, view: .front, draft: skip))
    let absent = CaptureDraft(confirmed: .init(labelText: "", note: "", present: false, count: 0))
    let real = try #require(rig.app.saveCapture(id, phase: .back, part: part.partId, view: .front, draft: absent))
    #expect(real.id == first.id)
    let history = rig.app.store.all("rentals/\(id)/revisions", as: Revision.self)
      .filter { $0.field == "skipped" }.sorted { $0.at < $1.at }
    #expect(history.map(\.target) == [first.id, first.id, first.id])
    #expect(history.map(\.by) == [.staff, .staff, .staff])
    #expect(history.map(\.old) == ["", reason, reason])
    #expect(history.map(\.new) == [reason, reason, ""])
    #expect(rig.app.rentalView(id)?.counts.missing.first?.missing == 2)
    #expect(rig.app.rentalView(id)?.skippedLines == [])
  }

  @Test func skipWithACarriedCountStillCounts() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let (part, id) = try rental(rig.app)
    _ = try #require(rig.app.saveCapture(id, phase: .out, part: part.partId, view: .front, draft: counted))
    var skip = counted
    skip.skipReason = reason
    let row = try #require(rig.app.saveCapture(id, phase: .out, part: part.partId, view: .label, draft: skip))
    let view = try #require(rig.app.rentalView(id))
    #expect(row.confirmed.count == 1)
    #expect(view.counts.counts.out == 1)
    #expect(view.count(for: part.partId, phase: .out) == 1)
    #expect(view.skips.revision(for: row)?.new == reason)
    #expect(view.skippedLines.isEmpty)
  }

  private func skippedLine(_ part: Part, phase: Phase) -> String {
    "\(part.label) (\(S.t("pair.\(phase.rawValue)"))): \(S.t("capture.skipped"))"
  }

  private func rental(_ app: AppModel) throws -> (Part, String) {
    let part = Part(partId: "plate", label: "Plate", qty: 2, views: [.front, .label])
    let kit = try #require(app.saveKit(name: "Plate kit", parts: [part], editing: nil))
    return (part, try #require(app.openRental(kit.id, due: .now)))
  }

  private func seedSkip(_ app: AppModel, _ id: String, phase: Phase, part: Part,
                        angle: ReturnWitnessLogic.View = .front) throws -> PartObservation {
    let draft = CaptureDraft(confirmed: .init(labelText: "", note: reason, present: false, count: 0))
    let row = try #require(app.saveCapture(id, phase: phase, part: part.partId, view: angle, draft: draft))
    let revision = Revision(id: Dates.newId(), rentalId: id, target: row.id, field: "skipped",
                            old: "", new: reason, by: .staff, at: row.at)
    try #require(app.commit([("rentals/\(id)/revisions", revision.id, revision)]))
    return row
  }
}
