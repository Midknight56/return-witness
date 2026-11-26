import ReturnWitnessLogic
import Testing

struct AIChecksTests {
  let checks = try! AIChecks(shared: Fixtures.shared)

  @Test func pictureProposals() throws {
    for (index, item) in try Fixtures.cases("ai/f1_pictures").enumerated() {
      let answer = try #require(item["answer"])
      let expected: LogicJSON? = item["valid"] == .bool(true) ? .object(["proposal": answer]) : nil
      #expect(checks.checkF1(answer) == expected, "Case \(index + 1)")
    }
  }

  @Test func typedMarks() throws {
    for (index, item) in try Fixtures.cases("ai/f2_notes").enumerated() {
      let labels = try #require(item["labels"]).decode([String].self)
      let note = try #require(item["note"]?.text)
      let expected = item["expected"] == .null ? nil : item["expected"]
      #expect(checks.checkF2(try #require(item["answer"]), note: note, labels: labels) == expected, "Case \(index + 1)")
    }
  }

  @Test func partComparisons() throws {
    for (index, item) in try Fixtures.cases("ai/f3_pairs").enumerated() {
      let out = try #require(item["out"]?.text)
      let back = try #require(item["back"]?.text)
      let expected = item["expected"] == .null ? nil : item["expected"]
      #expect(checks.checkF3(try #require(item["answer"]), back: back, out: out) == expected, "Case \(index + 1)")
    }
  }

  @Test func kitComparisons() throws {
    for (index, item) in try Fixtures.cases("ai/f4_kits").enumerated() {
      let kit = try #require(item["kit"]).decode([PartNotes].self)
      let fallback = try #require(item["fallback"])
      #expect(checks.checkF4(try #require(item["answer"]), kit: kit, fallback: fallback) == item["expected"], "Case \(index + 1)")
    }
  }

  @Test func noDamageNoteCannotGroundAMarkEvenWithAPartialQuote() throws {
    let answer = try LogicJSON(json: #"{"same":false,"changes":[{"quote":"damage","kind":"scratch"}]}"#)
    let checked = try #require(checks.checkF3(answer, back: "no damage"))
    #expect(checked["changes"] == .array([]))
    #expect(checked["same"] == .bool(true))
  }

  @Test func quotesAndLabelsAreExactCodeUnits() throws {
    let typed = try LogicJSON(json: #"{"marks":[{"part_label":"Café","text":"Dent","kind":"dent"}]}"#)
    let expected = try LogicJSON(json: #"{"marks":[{"part_label":"Café","text":"Dent","kind":"dent","needs_pick":true}]}"#)
    #expect(checks.checkF2(typed, note: "Dent", labels: ["Cafe\u{301}"]) == expected)
    let part = try LogicJSON(json: #"{"same":false,"changes":[{"quote":"Café","kind":"dent"}]}"#)
    #expect(checks.checkF3(part, back: "Cafe\u{301}") == .object(["same": .bool(false), "changes": .array([])]))
  }
}

extension AIChecksTests {
  @Test(arguments: [true, false])
  func sameRequiresNoCheckedChanges(grounded: Bool) throws {
    let recorded = try Fixtures.fixture("ai/recorded_device_answers")
    let answer = try #require(recorded["compare"])
    let checked = try #require(checks.checkF3(answer, back: grounded ? "Small scratch by the grip" : "Clean"))
    #expect(checked["same"] == .bool(!grounded))
    #expect(checked["changes"]?.array?.count == (grounded ? 1 : 0))
  }
}
