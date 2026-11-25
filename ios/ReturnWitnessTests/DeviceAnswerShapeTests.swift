import Foundation
import HybridKit
import ReturnWitnessLogic
import Testing
@testable import ReturnWitness

/// The device model's real answers to the note marks question, captured on 25 Nov 2026 (this Mac's system model, the
/// app's own prompt, instructions and 256 token cap). It sent the marks as a bare array, mostly in a code fence, never
/// as {"marks": [...]}, so every read said "Could not read marks from the note" (seen on an iPhone 16 Plus).
@MainActor
struct DeviceAnswerShapeTests {
  nonisolated static let note = "scratch on the lens hood, small dent on one tripod leg"
  nonisolated static let fenced = """
    ```json
    [
      {"part_label": "Camera body", "text": "scratch on the lens hood", "kind": "scratch"},
      {"part_label": "Tripod leg", "text": "small dent on one tripod leg", "kind": "dent"}
    ]
    ```
    """
  nonisolated static let bare = #"[{"part_label": "Camera body", "text": "scratch on the lens hood", "kind": "scratch"}, {"part_label": "Tripod leg", "text": "small dent on one tripod leg", "kind": "dent"}]"#

  private func checks() throws -> AIChecks {
    try AIChecks(shared: AppInfo.sharedURL)
  }

  @Test(arguments: [fenced, bare])
  func aFencedOrBareArrayStillReadsAsMarks(_ answer: String) throws {
    let json = try #require(AppModel.answerJSON(answer, arrayKey: "marks"), "the answer did not parse")
    let checked = try #require(try checks().checkF2(json, note: Self.note, labels: ["Camera body"]), "the check refused it")
    #expect(checked["marks"]?.array?.count == 2)
  }

  @Test func aFencedObjectStillReads() throws {
    let answer = "```json\n{\"same\": false, \"changes\": [{\"quote\": \"new dent\", \"kind\": \"dent\"}]}\n```"
    let json = try #require(AppModel.answerJSON(answer))
    #expect(try checks().checkF3(json, back: "new dent on the lid") != nil)
  }
}
