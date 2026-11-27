import Foundation
import HybridKit
import PDFKit
import Testing
@testable import ReturnWitness

@MainActor
struct JudgeWordsTests {
  @Test(arguments: [false, true])
  func tourExplainsOfflineEntryAndCloudPictureApproval(model: Bool) {
    #expect(Tour.line(2, model: model) == "You can type without signal. A picture leaves this device only if you approve.")
  }

  @Test func packetNamesTheClosingLine() {
    #expect(S.t("packet.add_closing") == "Add closing line")
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    #expect(rig.app.featureWords("f5_packet") == "Add a return closing line")
  }

  @Test func packetDistinguishesSummaryFromWorkspaceBackup() {
    #expect(S.t("packet.share_summary") == "Share summary")
    #expect(S.t("backup.workspace") == "Back up workspace")
    #expect(S.t("backup.contents").contains("all rentals"))
  }

  @Test(arguments: FailureKind.allCases)
  func ledgerHasPlainWordsForEveryFailure(_ failure: FailureKind) throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    var job = CloudJob(id: "job", kind: "f4_compare_kit", feature: "f4_compare_kit",
                       payload: "", deviceId: rig.app.prefs.deviceId, now: .now)
    job.lastError = failure
    let message = try #require(rig.app.jobError(job))
    #expect(message.hasPrefix("Last error: "))
    #expect(!message.contains(failure.rawValue))
    #expect(!message.contains("ledger.error."))
  }

  @Test func theFieldCameraStarterAlreadyIncludesAllEightParts() throws {
    let rig = Rig(workspace: false)
    defer { rig.fixture.cleanUp() }
    let starter = try #require(rig.app.starterKits.first { $0.name == "Field camera kit" })
    #expect(rig.app.startShop(name: "Pine Camera", starter: starter))
    #expect(rig.app.currentKits.first?.parts.map(\.label) == [
      "Camera body", "Short lens", "Battery charger", "Lens cap", "Carry strap", "Lens hood", "Mount plate", "Foam case",
    ])
  }

  @Test func kitComparisonIsAvailableBeforeClosure() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    enableRentalCloud(rig.app)
    let (_, id) = try rentalSample(rig.app)
    #expect(rig.app.startReturn(id))
    #expect(rig.app.kitCompareRequest(id) != nil)
    #expect(rig.app.closeRental(id, reason: "Renter left") != nil)
    #expect(rig.app.kitCompareRequest(id) == nil)
  }

  @Test func rentalExportsExcludeCloudJobFailures() async throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let (_, id) = try rentalSample(rig.app)
    let view = try #require(rig.app.rentalView(id))
    for kind in [FailureKind.serverBusy, .rateLimited] {
      var job = CloudJob(id: kind.rawValue, kind: "f4_compare_kit", feature: "f4_compare_kit",
                         target: id, payload: "", deviceId: rig.app.prefs.deviceId, now: .now)
      job.lastError = kind
      job.status = .failed
      try await rig.app.jobStore.save(job)
    }
    await rig.app.refreshJobs()
    #expect(rig.app.jobs.count == 2)
    let pdf = try #require(rig.app.packetPDF(view, draft: nil))
    let copy = try #require(rig.app.makeArchive())
    let exports = [
      rig.app.packetShareText(view, draft: nil),
      rig.app.pairDocument(view, pairs: view.pairs),
      try #require(PDFDocument(url: pdf)?.string),
      try String(contentsOf: copy, encoding: .utf8),
    ]
    for output in exports {
      #expect(!output.contains("server_busy"))
      #expect(!output.contains("rate_limited"))
    }
  }
}
