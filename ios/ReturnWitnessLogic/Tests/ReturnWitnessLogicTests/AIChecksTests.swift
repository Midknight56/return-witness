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

  @Test func damageWordsOverrideMissingPieceOnlyForTheirOwnMark() throws {
    let answer = try LogicJSON(json: #"{"marks":[{"part_label":"Bag zipper","text":"bag zipper broken","kind":"missing_piece"},{"part_label":"Lens cap","text":"lens cap missing","kind":"missing_piece"}]}"#)
    let checked = try #require(checks.checkF2(answer, note: "bag zipper broken, lens cap missing", labels: ["Bag zipper", "Lens cap"], device: true))
    #expect(checked["marks"]?.array?[0]["kind"] == .string("other"))
    #expect(checked["marks"]?.array?[1]["kind"] == .string("missing_piece"))
  }

  @Test(arguments: [
    ("screen cracked", "crack"), ("strap torn", "other"), ("charger missing", "missing_piece"),
    ("missing screw", "missing_piece"), ("case scratched", "scratch"),
  ])
  func damageWordsClassifyEachMark(text: String, kind: String) throws {
    let answer = try LogicJSON(json: #"{"marks":[{"part_label":"Case","text":"\#(text)","kind":"missing_piece"}]}"#)
    let checked = try #require(checks.checkF2(answer, note: text, labels: ["Case"], device: true))
    #expect(checked["marks"]?.array?.first?["kind"] == .string(kind), "\(text)")
  }

  @Test func partComparisons() throws {
    for (index, item) in try Fixtures.cases("ai/f3_pairs").enumerated() {
      let out = try #require(item["out"]?.text)
      let back = try #require(item["back"]?.text)
      let expected = item["expected"] == .null ? nil : item["expected"]
      #expect(checks.checkF3(try #require(item["answer"]), back: back, out: out) == expected, "Case \(index + 1)")
    }
  }

  @Test func phoneBankChipMisclassifiedAsScratchBecomesOther() throws {
    let recorded = try Fixtures.cases("phone-bank/compare").first {
      $0["id"]?.text == "rw-compare-09" && $0["raw"]?.array?.first?.text?.contains("chip 8 mm on filter ring") == true
    }
    let item = try #require(recorded)
    let answerText = try #require(item["raw"]?.array?.first?.text)
      .replacingOccurrences(of: "```json", with: "").replacingOccurrences(of: "```", with: "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let answer = try LogicJSON(json: answerText)
    let back = try #require(item["input"]?["back"]?.text)
    let checked = try #require(checks.checkF3(answer, back: back, device: true))
    #expect(checked["changes"]?.array?.first?["quote"] == .string("chip 8 mm on filter ring"))
    #expect(checked["changes"]?.array?.first?["kind"] == .string("other"))
  }

  @Test func replaysPhoneBankCompareAnswers() throws {
    var replayed = 0
    for item in try Fixtures.cases("phone-bank/compare") {
      guard let raw = item["raw"]?.array?.first?.text,
            let back = item["input"]?["back"]?.text,
            let out = item["input"]?["out"]?.text else { continue }
      let answerText = raw.replacingOccurrences(of: "```json", with: "")
        .replacingOccurrences(of: "```", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
      let answer = try LogicJSON(json: answerText)
      guard let checked = checks.checkF3(answer, back: back, out: out, device: true) else { continue }
      let expected = try #require(item["expect"]?["changes"]?.array)
      #expect(checked["changes"] == .array(expected), "\(item["id"]?.text ?? "case")")
      replayed += 1
    }
    #expect(replayed == 37)
  }

  @Test func replaysPhoneBankNoteMarkAnswers() throws {
    var replayed = 0
    for item in try Fixtures.cases("phone-bank/notemarks") {
      guard let raw = item["raw"]?.array?.first?.text, let note = item["input"]?["note"]?.text,
            let labels = item["input"]?["parts"]?.array?.compactMap(\.text) else { continue }
      let answerText = raw.replacingOccurrences(of: "```json", with: "")
        .replacingOccurrences(of: "```", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
      let answer = try LogicJSON(json: answerText)
      guard let checked = checks.checkF2(
        answer, note: note, labels: labels, device: true, onScreenLabel: item["input"]?["current"]?.text
      ) else { continue }
      #expect(checked["marks"] == item["expect"]?["marks"], "\(item["id"]?.text ?? "case")")
      replayed += 1
    }
    #expect(replayed == 41)
  }

  @Test func replaysPhoneBankPictureAnswers() throws {
    var replayed = 0
    for item in try Fixtures.cases("phone-bank/picture") {
      guard item["expect"]?["proposal"] != .null, let raw = item["raw"]?.array?.first?.text else { continue }
      let answerText = raw.replacingOccurrences(of: "```json", with: "")
        .replacingOccurrences(of: "```", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
      let answer = try LogicJSON(json: answerText)
      guard let checked = checks.checkF1(answer) else { continue }
      #expect(checked["proposal"] == item["expect"]?["proposal"], "\(item["id"]?.text ?? "case")")
      replayed += 1
    }
    #expect(replayed == 12)
  }

  @Test func deviceMarksOnlyKeepQuotesThatMayReportDamage() throws {
    let sweep = try Fixtures.fixture("ai/sweep_checks")
    for item in try #require(sweep["device_notes"]?.array) {
      let note = try #require(item["note"]?.text)
      let label = "Camera body"
      let scratchKind = item["scratch_kind"]?.text
      let kind = scratchKind == nil ? "other" : "scratch"
      let mark: [String: LogicJSON] = ["part_label": .string(label), "text": .string(note), "kind": .string(kind)]
      let answer = LogicJSON.object(["marks": .array([.object(mark)])])
      let checked = checks.checkF2(answer, note: note, labels: [label], device: true, requireGroundedMark: true,
                                   onScreenLabel: label)
      var ticked = mark
      ticked["kind"] = .string(item["device_kind"]?.text ?? scratchKind ?? kind)
      ticked["needs_pick"] = .bool(false)
      let expected: [LogicJSON] = item["keep"] == .bool(true) ? [.object(ticked)] : []
      #expect(checked?["marks"] == .array(expected), "\(note)")
      let nonDevice = checks.checkF2(answer, note: note, labels: [label])
      #expect(nonDevice?["marks"]?.array?.first?["kind"] == .string(kind), "\(note)")
    }
  }

  @Test func deviceComparisonsKeepNewDamageAndCheckTheChangeKind() throws {
    let sweep = try Fixtures.fixture("ai/sweep_checks")
    for item in try #require(sweep["device_comparisons"]?.array) {
      let out = try #require(item["out"]?.text)
      let back = try #require(item["back"]?.text)
      let quote = item["quote"]?.text ?? back
      let kind = item["kind"]?.text
      let change = LogicJSON.object(["quote": .string(quote), "kind": .string("scratch")])
      let answer = LogicJSON.object(["same": .bool(false), "changes": .array([change])])
      let checked = try #require(checks.checkF3(answer, back: back, out: out, device: true, requireGroundedChange: true))
      let expected: [LogicJSON] = kind.map {
        [.object(["quote": .string(quote), "kind": .string($0), "status": .string("unsure")])]
      } ?? []
      #expect(checked["same"] == (item["same"] ?? .bool(kind == nil)), "\(back)")
      #expect(checked["changes"] == .array(expected), "\(back)")
      let nonDevice = try #require(checks.checkF3(answer, back: back, out: out))
      #expect(nonDevice["changes"] == .array([
        .object(["quote": .string(quote), "kind": .string("scratch"), "status": .string("unsure")]),
      ]), "\(back)")
    }
  }

  @Test func deviceQuotesDropOnlyAGroundedLeadingAnd() throws {
    let device = try LogicJSON(json: #"{"same":false,"changes":[{"quote":"AnD Dent","kind":"crack"}]}"#)
    let shortened = try LogicJSON(json: #"[{"quote":"Dent","kind":"crack","status":"unsure"}]"#)
    let original = try LogicJSON(json: #"[{"quote":"AnD Dent","kind":"crack","status":"unsure"}]"#)
    #expect(checks.checkF3(device, back: "scratch AnD Dent", device: true)?["changes"] == shortened)
    #expect(checks.checkF3(device, back: "Dent", device: true)?["changes"] == .array([]))
    #expect(checks.checkF3(device, back: "scratch AnD Dent")?["changes"] == original)

    let mark = try LogicJSON(json: #"{"marks":[{"part_label":"Ring","text":"AND Dented rim","kind":"other"}]}"#)
    let expected = try LogicJSON(json: #"[{"part_label":"Ring","text":"Dented rim","kind":"dent","needs_pick":false}]"#)
    let cloud = try LogicJSON(json: #"[{"part_label":"Ring","text":"AND Dented rim","kind":"other","needs_pick":false}]"#)
    let note = "Ring has a scratch AND Dented rim"
    #expect(checks.checkF2(mark, note: note, labels: ["Ring"], device: true)?["marks"] == expected)
    #expect(checks.checkF2(mark, note: "Ring has a Dented rim", labels: ["Ring"], device: true)?["marks"] == .array([]))
    #expect(checks.checkF2(mark, note: note, labels: ["Ring"])?["marks"] == cloud)
  }

  @Test(arguments: [
    ("dent", "dent"), ("dents", "dent"), ("dented", "dent"),
    ("crack", "crack"), ("cracks", "crack"), ("cracked", "crack"),
    ("scratch", "scratch"), ("scratches", "scratch"), ("scratched", "scratch"),
    ("missing", "missing_piece"),
    ("dirt", "dirt"), ("dirty", "dirt"), ("stain", "dirt"), ("stained", "dirt"), ("sand", "dirt"),
    ("scratch and dent", "other"), ("it was a smudge", "other"), ("chip 8 mm on filter ring", "other"),
    ("❌ broken", "other"), ("brandy and sandstone", "other"),
  ])
  func deviceOtherNeedsExactlyOneDamageWord(quote: String, kind: String) {
    let change = LogicJSON.object(["quote": .string(quote), "kind": .string("other")])
    let answer = LogicJSON.object(["same": .bool(false), "changes": .array([change])])
    let expectedChange = LogicJSON.object(["quote": .string(quote), "kind": .string(kind), "status": .string("unsure")])
    #expect(checks.checkF3(answer, back: quote, device: true)?["changes"] == .array([expectedChange]))

    let mark = LogicJSON.object(["part_label": .string("Ring"), "text": .string(quote), "kind": .string("other")])
    let note = LogicJSON.object(["marks": .array([mark])])
    let expectedMark = LogicJSON.object([
      "part_label": .string("Ring"), "text": .string(quote), "kind": .string(kind), "needs_pick": .bool(false),
    ])
    #expect(checks.checkF2(note, note: "Ring: \(quote)", labels: ["Ring"], device: true)?["marks"] == .array([expectedMark]))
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
