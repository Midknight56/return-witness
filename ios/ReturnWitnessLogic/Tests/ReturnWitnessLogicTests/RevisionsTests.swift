import ReturnWitnessLogic
import Testing

struct RevisionsTests {
  let rules = try! ReturnRules(shared: Fixtures.shared)

  @Test func appendsNoteFlagAndCountChangesWithoutMutatingHistory() throws {
    let observation: PartObservation = try Fixtures.record("observations")
    let prior: Revision = try Fixtures.record("revisions")
    let golden = try Fixtures.fixture("logic/revision_cases")
    for (field, edit) in [("note", ConfirmedEdit.note(try #require(golden["note"]?["new"]?.text))),
                          ("present", .present(false)), ("count", .count(0))] {
      let expected = try #require(golden[field]).decode(Revision.self)
      var input = observation
      if field == "present" { input.confirmed.count = 0 }
      let result = try editConfirmedField(input, history: [prior], edit: edit, id: expected.id, at: expected.at, rules: rules)
      var changed = input
      changed.updatedAt = expected.at
      changed.revision += 1
      switch edit {
      case let .note(note): changed.confirmed.note = note
      case let .present(present): changed.confirmed.present = present
      case let .count(count): changed.confirmed.count = count
      case let .labelText(text): changed.confirmed.labelText = text
      }
      #expect(result.record == changed)
      #expect(result.revisions == [prior, expected])
    }
    let unchanged = try editConfirmedField(observation, history: [prior], edit: .present(true), id: prior.id, at: prior.at, rules: rules)
    #expect(unchanged.record == observation)
    #expect(unchanged.revisions == [prior])
  }

  @Test func rejectsInvalidConfirmedCounts() throws {
    let observation: PartObservation = try Fixtures.record("observations")
    let prior: Revision = try Fixtures.record("revisions")
    for edit: ConfirmedEdit in [.count(100), .present(false)] {
      #expect(throws: LogicError.invalidConfirmedCount) {
        try editConfirmedField(observation, history: [prior], edit: edit, id: prior.id, at: prior.at, rules: rules)
      }
    }
  }
}
