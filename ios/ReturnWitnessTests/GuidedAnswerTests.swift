import Foundation
import HybridKit
import ReturnWitnessLogic
import Testing
@testable import ReturnWitness

@MainActor
struct GuidedAnswerTests {
  private func checks() throws -> AIChecks { try AIChecks(shared: AppInfo.sharedURL) }

  /// The guided answers fill the app's own schemas, so the checks keep them.
  @Test func guidedNoteMarksMatchTheSchema() throws {
    let answer = NoteMarksAnswer(marks: [NoteMarkAnswer(part_label: "Camera body", text: "scratch on the lens hood", kind: .scratch)])
    let json = try #require(AppModel.answerJSON(answer.generatedContent.jsonString, arrayKey: "marks"))
    #expect(try checks().checkF2(json, note: "scratch on the lens hood, small dent on one tripod leg", labels: ["Camera body"])?["marks"]?.array?.count == 1)
  }

  @Test func guidedComparePartMatchesTheSchema() throws {
    let answer = ComparePartAnswer(same: false, changes: [ChangeAnswer(quote: "new dent", kind: .dent)])
    let json = try #require(AppModel.answerJSON(answer.generatedContent.jsonString))
    #expect(try checks().checkF3(json, back: "new dent on the lid") != nil)
  }
}
