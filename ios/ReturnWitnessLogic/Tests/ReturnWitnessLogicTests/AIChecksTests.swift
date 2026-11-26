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

  @Test func noteMarksUseThePartOnTheCaptureCard() throws {
    let fixture = try Fixtures.fixture("ai/note_capture_part")
    let labels = try #require(fixture["labels"]).decode([String].self)
    let onScreenLabel = try #require(fixture["onScreen"]?.text)
    for item in try #require(fixture["cases"]?.array) {
      let note = try #require(item["note"]?.text)
      let marks = try #require(item["marks"]?.array)
      let picks = try #require(item["picks"]?.array)
      let expected: [LogicJSON] = try zip(marks, picks).map { mark, pick in
        var fields = try #require(mark.object)
        fields["needs_pick"] = pick
        return .object(fields)
      }
      let checked = checks.checkF2(
        .object(["marks": .array(marks)]), note: note, labels: labels, device: true, requireGroundedMark: true,
        onScreenLabel: onScreenLabel
      )
      #expect(checked?["marks"] == .array(expected), "\(note)")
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

  @Test func sweepPicturePlaceholdersLeaveTheFieldsBlank() throws {
    let sweep = try Fixtures.fixture("ai/sweep_checks")
    for item in try #require(sweep["pictures"]?.array) {
      let proposal = checks.checkF1(try #require(item["answer"]))?["proposal"]
      #expect(proposal?["object"] == item["object"])
      #expect(proposal?["label_text"] == item["label"])
    }
  }

  @Test func unmentionedOrMisspelledPartNeedsAPickOutsideTheDevicePath() throws {
    let sweep = try Fixtures.fixture("ai/sweep_checks")
    let notes = try #require(sweep["notes"]?.array)
    for item in [notes[0], notes[1], notes[5]] {
      let note = try #require(item["note"]?.text)
      let marks = try #require(item["marks"])
      let checked = checks.checkF2(.object(["marks": marks]), note: note, labels: ["Camera body"])
      #expect(checked?["marks"]?.array?.first?["needs_pick"] == .bool(true), "\(note)")
    }
  }

  @Test func kitCompareDropsRestatementsAndNoDamageButKeepsNewNumbers() throws {
    let sweep = try Fixtures.fixture("ai/sweep_checks")
    for item in try #require(sweep["comparisons"]?.array) where item["keep"] != .null {
      let out = try #require(item["out"]?.text)
      let back = try #require(item["back"]?.text)
      var answer = try #require(item["answer"]?.object)
      answer["part_id"] = .string("camera")
      let kit = [PartNotes(partId: "camera", out: [out], back: [back])]
      let checked = checks.checkF4(.object(["parts": .array([.object(answer)])]), kit: kit, fallback: .null)
      let part = try #require(checked["parts"]?.array?.first)
      let indices = try #require(item["keep"]?.array).compactMap(\.integer)
      let quotes = indices.compactMap { answer["changes"]?.array?[$0]["quote"]?.text }
      #expect(part["changes"]?.array?.compactMap { $0["quote"]?.text } == quotes, "\(out) → \(back)")
      #expect(part["same"] == .bool(quotes.isEmpty), "\(out) → \(back)")
    }
  }

  @Test func kitCompareBadQuoteAloneDoesNotMakeTheNotesSame() throws {
    let answer = try LogicJSON(json: #"{"parts":[{"part_id":"camera","same":false,"changes":[{"quote":"Invented","kind":"dent"}]}]}"#)
    let kit = [PartNotes(partId: "camera", out: ["Clean"], back: ["Dent on rim"])]
    let part = checks.checkF4(answer, kit: kit, fallback: .null)["parts"]?.array?.first
    #expect(part?["same"] == .bool(false))
    #expect(part?["changes"] == .array([]))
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
