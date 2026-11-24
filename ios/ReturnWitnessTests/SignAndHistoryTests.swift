import Foundation
import HybridKit
import ReturnWitnessLogic
import Testing
import UIKit
@testable import ReturnWitness

@MainActor
struct SignAndHistoryTests {
  @Test func closingRequiresSignaturesOrAReasonAndAddsTheRentalToHistory() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let (_, id) = try rentalSample(rig.app)
    #expect(rig.app.startReturn(id))
    #expect(rig.app.closeRental(id, reason: "")?.reason == .signaturesOrReasonRequired)
    #expect(rig.app.closedRentals.isEmpty)
    #expect(rig.app.closeRental(id, reason: "Renter left before signing")?.reason == .reasonProvided)
    #expect(rig.app.closedRentals.map(\.id) == [id])
    let view = try #require(rig.app.rentalView(id))
    #expect(view.rental.closeReason == "Renter left before signing")
    #expect(rig.app.packetSummary(view).contains("Expected: 2."))
  }
}

extension SignAndHistoryTests {
  @Test func fourSignaturesCloseAndTheCopyKeepsPicturesAndHistory() throws {
    let rig = Rig()
    let target = Rig(workspace: false)
    defer { rig.fixture.cleanUp(); target.fixture.cleanUp() }
    let (kit, id) = try rentalSample(rig.app)
    let part = try #require(kit.parts.first)
    let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).pngData { context in
      UIColor.black.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
    }
    for phase in Phase.allCases {
      if phase == .back { #expect(rig.app.startReturn(id)) }
      for party in SigningParty.allCases {
        #expect(rig.app.signRental(id, phase: phase, party: party, drawing: image))
      }
    }
    var draft = CaptureDraft(confirmed: .init(labelText: "", note: "Rim dent", present: true, count: 2))
    draft.photo = FilePart(mimeType: "image/png", data: image)
    draft.marks = [.init(partId: part.partId, text: "Rim dent", kind: .dent)]
    let capture = try #require(rig.app.saveCapture(id, phase: .back, part: part.partId, view: .front, draft: draft))
    let photo = try #require(capture.photoLocalId)
    #expect(rig.app.closeRental(id, reason: "")?.reason == .signed)
    let archive = try #require(rig.app.makeArchive())
    guard case let .ready(key, _, _, count) = target.app.restore(from: archive) else {
      Issue.record("The rental copy could not be read")
      return
    }
    #expect(count == 5)
    #expect(target.app.openOlderWorkspace(key))
    #expect(target.app.closedRentals.map(\.id) == [id])
    #expect(target.app.tagHistory("desk a").map(\.mark.text) == ["Rim dent"])
    #expect(target.app.evidence(Evidence.picture(photo)) == image)
    #expect(target.app.evidence(Evidence.signature(id, phase: .back, party: .renter)) == image)
  }
}
