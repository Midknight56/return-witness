import Foundation

public struct AIChecks: Sendable {
  private enum Limit: String, CaseIterable {
    case objectMaxWords = "object_max_words"
    case marksMax = "marks_max"
    case objectMaxLength = "object_max_length"
    case labelTextMaxLength = "label_text_max_length"
    case proposedMarkTextMaxLength = "proposed_mark_text_max_length"
    case markTextMaxLength = "mark_text_max_length"
    case quoteMaxLength = "quote_max_length"
  }

  private static let picture = "ai/f1_picture.schema.json"
  private let limits: [Limit: Int]
  private let comparisonWords: ComparisonWords
  let schemas: DomainSchemas
  let writing: WritingRules

  public init(shared: URL) throws {
    let limits = try readLimits(Limit.self, from: shared.appending(path: "rules/ai_rules.json"))
    var schemas = try DomainSchemas(shared: shared)
    try schemas.replaceLimit(limits[.objectMaxLength]!, file: Self.picture, path: ["properties", "object", "maxLength"])
    try schemas.replaceLimit(limits[.labelTextMaxLength]!, file: Self.picture, path: ["properties", "label_text", "maxLength"])
    try schemas.replaceLimit(limits[.marksMax]!, file: Self.picture, path: ["properties", "marks", "maxItems"])
    try schemas.replaceLimit(
      limits[.proposedMarkTextMaxLength]!, file: "domain_enums.json",
      path: ["$defs", "proposed_mark", "properties", "text", "maxLength"]
    )
    self.limits = limits
    self.schemas = schemas
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    comparisonWords = try decoder.decode(ComparisonWords.self, from: Data(contentsOf: shared.appending(path: "rules/ai_words.json")))
    writing = try JSONDecoder().decode(WritingRules.self, from: Data(contentsOf: shared.appending(path: "rules/writing-words.json")))
  }

  public func checkF1(_ answer: LogicJSON) -> LogicJSON? {
    guard schemas.isValid(answer, schema: Self.picture), var fields = answer.object,
          let object = fields["object"]?.text, let label = fields["label_text"]?.text,
          pictureDescriptionFits(object) else { return nil }
    fields["object"] = .string(comparisonWords.pictureText(object, label: false))
    fields["label_text"] = .string(comparisonWords.pictureText(label, label: true))
    return .object(["proposal": .object(fields)])
  }

  public func pictureDescriptionFits(_ text: String) -> Bool {
    LogicText.wordCount(text) <= limits[.objectMaxWords]!
  }

  public func isNoDamageNoteQuote(_ note: String, quote: String) -> Bool {
    exactQuote(quote, in: note, limit: limits[.markTextMaxLength]!) && comparisonWords.onlyNoDamageClauses(quote)
  }

  public func checkF2(
    _ answer: LogicJSON, note: String, labels: [String], device: Bool = false, requireGroundedMark: Bool = false,
    onScreenLabel: String? = nil
  ) -> LogicJSON? {
    guard var fields = answer.object, let marks = fields["marks"]?.array else { return nil }
    let prepared = marks.map { mark -> (mark: LogicJSON, missingKind: Bool) in
      guard device, var row = mark.object, row["kind"] == nil else { return (mark, false) }
      row["kind"] = .string(MarkKind.other.rawValue)
      return (.object(row), true)
    }
    fields["marks"] = .array(prepared.map(\.mark))
    guard schemas.isValid(.object(fields), schema: "ai/f2_note_marks.schema.json") else { return nil }
    let grounded = prepared.filter { mark, _ in
      guard let quote = mark["text"]?.text else { return false }
      return exactQuote(quote, in: note, limit: limits[.markTextMaxLength]!)
    }
    guard !requireGroundedMark || marks.isEmpty || !grounded.isEmpty else { return nil }
    let noteWords = comparisonWords.contentWords(note)
    let onlyLabel = device && labels.count == 1 ? labels.first : nil
    let cardLabel = onScreenLabel.flatMap { card in
      labels.first { $0.utf8.elementsEqual(card.utf8) }
    }
    let checked: [LogicJSON] = grounded.compactMap { mark, missingKind in
      guard var fields = mark.object, let original = fields["text"]?.text, let label = fields["part_label"]?.text,
            !device || !comparisonWords.onlyNoDamageClauses(original) else { return nil }
      let quote = checkedQuote(original, device: device)
      guard !LogicText.isBlank(quote) else { return nil }
      let isKnownLabel = labels.contains { $0.utf8.elementsEqual(label.utf8) }
      let needsPick: Bool
      if let onlyLabel {
        fields["part_label"] = .string(onlyLabel)
        needsPick = false
      } else if let cardLabel, cardLabel.utf8.elementsEqual(label.utf8) || (device && !isKnownLabel) {
        let quoteWords = comparisonWords.contentWords(quote)
        needsPick = !comparisonWords.namesPart(cardLabel, in: quoteWords, allowTypo: false) && labels.contains {
          !$0.utf8.elementsEqual(cardLabel.utf8) && comparisonWords.namesPart($0, in: quoteWords, allowTypo: false)
        }
        if !needsPick { fields["part_label"] = .string(cardLabel) }
      } else {
        needsPick = missingKind || !isKnownLabel || !comparisonWords.namesPart(label, in: noteWords, allowTypo: device)
      }
      fields["text"] = .string(quote)
      if !missingKind, let kind = fields["kind"] {
        fields["kind"] = checkedKind(kind, quote: quote, device: device)
      }
      // A part named with a damage word ("bag zipper broken") is damage, not a missing piece.
      if fields["kind"]?.text == MarkKind.missingPiece.rawValue, let damage = comparisonWords.damageKind(in: quote) {
        fields["kind"] = .string(damage)
      }
      fields["needs_pick"] = .bool(needsPick)
      return .object(fields)
    }
    return .object(["marks": .array(checked)])
  }

  public func checkF3(
    _ answer: LogicJSON, back: String, out: String = "", device: Bool = false, requireGroundedChange: Bool = false
  ) -> LogicJSON? {
    guard schemas.isValid(answer, schema: "ai/f3_compare_part.schema.json") else { return nil }
    let grounded = groundedChanges(answer, back: [back])
    // A device read can retry a bad quote. A grounded quote can still describe no new damage.
    guard !requireGroundedChange || !grounded.isEmpty || answer["changes"]?.array?.isEmpty == true else { return nil }
    return .object(checkedPart(answer, grounded: grounded, out: [out], back: [back], device: device))
  }

  public func checkF4(_ answer: LogicJSON, kit: [PartNotes], fallback: LogicJSON) -> LogicJSON {
    guard schemas.isValid(answer, schema: "ai/f4_compare_kit.schema.json") else { return fallback }

    let modelParts = indexParts(answer)
    let fallbackParts = indexParts(fallback)
    let checkedParts: [LogicJSON] = kit.compactMap { part in
      let id = Array(part.partId.utf8)
      if let modelPart = modelParts[id] {
        let grounded = groundedChanges(modelPart, back: part.back)
        var fields = checkedPart(modelPart, grounded: grounded, out: part.out, back: part.back)
        fields["part_id"] = .string(part.partId)
        return .object(fields)
      }
      return fallbackParts[id]
    }
    return .object(["parts": .array(checkedParts)])
  }

  private func checkedKind(_ kind: LogicJSON, quote: String, device: Bool) -> LogicJSON {
    guard device else { return kind }
    switch kind.text {
    case MarkKind.scratch.rawValue:
      return comparisonWords.namesScratch(quote) ? kind : .string(MarkKind.other.rawValue)
    case MarkKind.other.rawValue:
      return comparisonWords.singleDamageKind(in: quote).map { .string($0.rawValue) } ?? kind
    default:
      return kind
    }
  }

  private func checkedQuote(_ quote: String, device: Bool) -> String {
    guard device, let prefix = quote.range(of: "and ", options: [.anchored, .caseInsensitive, .literal]) else {
      return quote
    }
    return String(quote[prefix.upperBound...])
  }

  private func checkedPart(
    _ answer: LogicJSON, grounded: [LogicJSON], out: [String], back: [String], device: Bool = false
  ) -> [String: LogicJSON] {
    func unchanged(_ note: String) -> Bool {
      comparisonWords.saysNoDamage(note) || (device && comparisonWords.onlyNoDamageClauses(note))
        || out.contains { comparisonWords.restates($0, note) || (device && comparisonWords.explicitlyRestates($0, note)) }
    }
    let changedNotes = back.filter { !unchanged($0) }
    let changes: [LogicJSON] = grounded.compactMap { change in
      guard var fields = change.object, let original = fields["quote"]?.text, let kind = fields["kind"],
            !unchanged(original), !(device && comparisonWords.onlyReportsReturn(original)),
            changedNotes.contains(where: { exactQuote(original, in: $0, limit: limits[.quoteMaxLength]!) })
      else { return nil }
      let quote = checkedQuote(original, device: device)
      guard !LogicText.isBlank(quote) else { return nil }
      fields["quote"] = .string(quote)
      fields["kind"] = checkedKind(kind, quote: quote, device: device)
      return .object(fields)
    }
    let same = changes.isEmpty && (answer["same"] == .bool(true) || (!back.isEmpty && changedNotes.isEmpty))
    return ["same": .bool(same), "changes": .array(changes)]
  }

  private func groundedChanges(_ answer: LogicJSON, back: [String]) -> [LogicJSON] {
    (answer["changes"]?.array ?? []).compactMap { change in
      guard var fields = change.object, let quote = fields["quote"]?.text,
            back.contains(where: { exactQuote(quote, in: $0, limit: limits[.quoteMaxLength]!) }) else { return nil }
      fields["status"] = .string(MarkStatus.unsure.rawValue)
      return .object(fields)
    }
  }
}

private func exactQuote(_ quote: String, in note: String, limit: Int) -> Bool {
  quote.unicodeScalars.count <= limit && !LogicText.isBlank(quote)
    && note.range(of: quote, options: .literal) != nil
}

private func indexParts(_ answer: LogicJSON) -> [[UInt8]: LogicJSON] {
  var index: [[UInt8]: LogicJSON] = [:]
  for part in answer["parts"]?.array ?? [] {
    if let id = part["part_id"]?.text { index[Array(id.utf8)] = part }
  }
  return index
}
