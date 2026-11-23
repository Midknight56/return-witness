import ReturnWitnessLogic
import Testing

struct MarksTests {
  @Test func startsReturnMarkUnsure() throws {
    var sample: Mark = try Fixtures.record("marks")
    sample.firstSeen = .back
    let created = createMark(sample)
    #expect(created.status == .unsure)
    #expect(created.id == sample.id)
    #expect(created.text == sample.text)
    #expect(created.firstSeen == .back)
  }

  @Test func onlyAPersonChangesStatus() throws {
    let mark = createMark(try Fixtures.record("marks"))
    for status in MarkStatus.allCases {
      #expect(try setMarkStatus(mark, status: status, actor: "person").status == status)
      #expect(mark.status == .unsure)
    }
    for actor in ["model", "staff", "device", "cloud", ""] {
      #expect(throws: LogicError.markNeedsPerson) { try setMarkStatus(mark, status: .new, actor: actor) }
    }
  }
}
