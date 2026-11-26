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
    guard schemas.isValid(answer, schema: Self.picture), let object = answer["object"]?.text,
          LogicText.wordCount(object) <= limits[.objectMaxWords]! else { return nil }
    return .object(["proposal": answer])
  }

  public func checkF2(_ answer: LogicJSON, note: String, labels: [String]) -> LogicJSON? {
    guard schemas.isValid(answer, schema: "ai/f2_note_marks.schema.json"), let marks = answer["marks"]?.array else {
      return nil
    }
    let checked: [LogicJSON] = marks.compactMap { mark in
      guard var fields = mark.object, let quote = fields["text"]?.text, let label = fields["part_label"]?.text,
            exactQuote(quote, in: note, limit: limits[.markTextMaxLength]!) else { return nil }
      fields["needs_pick"] = .bool(!labels.contains { $0.utf8.elementsEqual(label.utf8) })
      return .object(fields)
    }
    return .object(["marks": .array(checked)])
  }

  public func checkF3(_ answer: LogicJSON, back: String, out: String = "", requireGroundedChange: Bool = false) -> LogicJSON? {
    guard schemas.isValid(answer, schema: "ai/f3_compare_part.schema.json") else { return nil }
    let grounded = groundedChanges(answer, back: [back])
    // A device read can retry a bad quote. A grounded quote can still describe no new damage.
    guard !requireGroundedChange || !grounded.isEmpty || answer["changes"]?.array?.isEmpty == true else { return nil }
    let unchanged = comparisonWords.saysNoDamage(back) || comparisonWords.restates(out, back)
    let changes = unchanged ? [] : grounded.filter { change in
      guard let quote = change["quote"]?.text else { return false }
      return !comparisonWords.saysNoDamage(quote) && !comparisonWords.restates(out, quote)
    }
    let same = changes.isEmpty && (answer["same"] == .bool(true) || unchanged)
    return .object(["same": .bool(same), "changes": .array(changes)])
  }

  public func checkF4(_ answer: LogicJSON, kit: [PartNotes], fallback: LogicJSON) -> LogicJSON {
    guard schemas.isValid(answer, schema: "ai/f4_compare_kit.schema.json") else { return fallback }

    let modelParts = indexParts(answer)
    let fallbackParts = indexParts(fallback)
    let checkedParts: [LogicJSON] = kit.compactMap { part in
      let id = Array(part.partId.utf8)
      if let modelPart = modelParts[id] {
        var fields = checkedPart(modelPart, back: part.back)
        fields["part_id"] = .string(part.partId)
        return .object(fields)
      }
      return fallbackParts[id]
    }
    return .object(["parts": .array(checkedParts)])
  }

  private func checkedPart(_ answer: LogicJSON, back: [String]) -> [String: LogicJSON] {
    let changes = groundedChanges(answer, back: back)
    return ["same": .bool(answer["same"] == .bool(true) && changes.isEmpty), "changes": .array(changes)]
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
