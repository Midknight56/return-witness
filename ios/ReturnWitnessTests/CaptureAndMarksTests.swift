import Foundation
import ReturnWitnessLogic
import Testing
@testable import ReturnWitness

@MainActor
struct CaptureAndMarksTests {
  @Test func editingCaptureSavesRevisionsAndFoundLateUpdatesCounts() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let (kit, id) = try rentalSample(rig.app)
    let part = try #require(kit.parts.first)
    var draft = CaptureDraft(confirmed: .init(labelText: "", note: "Clean", present: true, count: 2))
    let first = try #require(rig.app.saveCapture(id, phase: .out, part: part.partId, view: .front, draft: draft))
    draft.confirmed.note = "Clean face"
    let edited = try #require(rig.app.saveCapture(id, phase: .out, part: part.partId, view: .front, draft: draft))
    #expect(edited.id == first.id && edited.revision == first.revision + 1)
    #expect(rig.app.store.all("rentals/\(id)/revisions", as: Revision.self).map(\.old) == ["Clean"])
    #expect(rig.app.startReturn(id))
    #expect(rig.app.saveCapture(id, phase: .out, part: part.partId, view: .front, draft: draft) == nil)
    draft.confirmed = .init(labelText: "", note: "Rim dent", present: true, count: 1)
    draft.marks = [.init(partId: part.partId, text: "Rim dent", kind: .dent)]
    _ = try #require(rig.app.saveCapture(id, phase: .back, part: part.partId, view: .front, draft: draft))
    let before = try #require(rig.app.rentalView(id))
    #expect(before.counts.missing.first?.missing == 1)
    let mark = try #require(before.marks.first)
    #expect(mark.status == .unsure)
    #expect(rig.app.reviewMark(mark, status: .new))
    #expect(rig.app.rentalView(id)?.marks.first?.status == .new)
    #expect(rig.app.foundLate(id, part: part.partId, note: "Found in case"))
    #expect(rig.app.rentalView(id)?.counts.missing.isEmpty == true)
  }
}
