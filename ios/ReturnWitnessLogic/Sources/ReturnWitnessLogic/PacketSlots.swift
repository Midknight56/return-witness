import Foundation

public struct PacketResult: Sendable, Equatable {
  public enum Source: String, Sendable { case model, builtin }
  public enum Refusal: String, Sendable { case schema, number, slots, wording }
  public let body: String
  public let source: Source
  public let reason: Refusal?
}

extension AIChecks {
  public func checkF5(
    _ answer: LogicJSON, facts input: LogicJSON, slots: [String: String], words: [String: String]
  ) throws -> PacketResult {
    let facts = try PacketFacts(input)
    func fallback(_ reason: PacketResult.Refusal) -> PacketResult {
      PacketResult(body: builtinPacket(facts, slots: slots, words: words), source: .builtin, reason: reason)
    }

    guard schemas.isValid(answer, schema: "ai/f5_packet.schema.json"), let draft = answer["body"]?.text,
          !LogicText.isBlank(draft) else { return fallback(.schema) }
    guard let body = fillSlots(draft, slots: slots) else { return fallback(.slots) }
    guard numbersInFacts(draft, facts: facts) else { return fallback(.number) }
    guard !amountOrBlame.hasMatch(in: draft) else { return fallback(.wording) }
    guard marksStayWithTheirPart(draft, facts: facts, input: input) else { return fallback(.wording) }
    return PacketResult(body: body, source: .model, reason: nil)
  }
}

private let requiredSlots: Set<String> = ["SHOP", "DATE"]
private let slotPattern = try! NSRegularExpression(pattern: #"\{\{([^{}]*)\}\}"#)
private let braces = try! NSRegularExpression(pattern: #"\{\{|\}\}"#)
private let templatePattern = try! NSRegularExpression(pattern: #"\{([a-z]+)\}"#)
private let digitHyphen = try! NSRegularExpression(pattern: #"(?<=\p{Nd})-(?=\p{Nd})"#)
private let numberPattern = try! NSRegularExpression(
  pattern: #"[+\-−]?(?:(?:\p{Nd}+(?:,\p{Nd}{3})+|\p{Nd}+)(?:\.\p{Nd}+)?|\.\p{Nd}+)(?:[eE][+\-]?\p{Nd}+)?|\p{N}+"#
)
private let wordStart = "(?<![a-zA-Z0-9_])"
private let wordEnd = "(?![a-zA-Z0-9_])"
private let amountOrBlame = try! NSRegularExpression(
  pattern: #"\p{Sc}|"# + wordStart
    + #"(?:money|fees?|charges?|charged|charging fees?|costs?|paid|pay|payment|prices?|fines?|penalt(?:y|ies)|liable|liability|fault|blame[ds]?|responsib(?:le|ility)|caused|dollars?|euros?|pounds? sterling|usd|eur|gbp)"#
    + wordEnd,
  options: .caseInsensitive
)

private let numberWords = [
  "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine",
  "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen",
]
private let largerNumberWords = [
  "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety",
  "hundred", "thousand", "million", "billion", "trillion",
]
private let wordNumberPattern: NSRegularExpression = {
  let words = "(?:" + (numberWords + largerNumberWords).joined(separator: "|") + ")"
  return try! NSRegularExpression(pattern: wordStart + words + "(?:[ -]+" + words + ")*" + wordEnd)
}()

private func normalizedNumbers(_ text: String) -> [Double] {
  // A hyphen between digits separates numbers, as in an asset label.
  let normalized = text.precomposedStringWithCompatibilityMapping
  let separated = digitHyphen.stringByReplacingMatches(
    in: normalized, range: NSRange(normalized.startIndex..., in: normalized), withTemplate: " "
  )
  return matches(numberPattern, in: separated).map { token in
    let cleaned = token.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: "−", with: "-")
    return Double(cleaned) ?? .nan
  }
}

private func numbersInFacts(_ body: String, facts: PacketFacts) -> Bool {
  let factText = facts.missing.map(\.label) + facts.marks.map(\.text)
  let counts = [facts.counts.expected, facts.counts.out, facts.counts.back] + facts.missing.map(\.missing)
  let allowed = Set(counts.map(Double.init) + factText.flatMap(normalizedNumbers).filter(\.isFinite))
  guard normalizedNumbers(body).allSatisfy({ $0.isFinite && allowed.contains($0) }) else { return false }

  let copiedWords = Set(factText.flatMap { matches(wordNumberPattern, in: $0.lowercased()) })
  return matches(wordNumberPattern, in: body.lowercased()).allSatisfy { words in
    copiedWords.contains(words) || allowed.contains(Double(numberWords.firstIndex(of: words) ?? -1))
  }
}

private let sentenceEnd = try! NSRegularExpression(pattern: #"[.!?](?=\s|\z)|\n"#)
private let trailingStops = try! NSRegularExpression(pattern: #"[.!?\s]+\z"#)
private let missingWord = partNamePattern("missing")

private func normalizedWords(_ text: String) -> String {
  text.precomposedStringWithCompatibilityMapping.lowercased()
}

private func partNamePattern(_ name: String) -> NSRegularExpression {
  let literal = NSRegularExpression.escapedPattern(for: name)
  return try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}_])"# + literal + #"(?![\p{L}\p{N}_])"#)
}

private func marksStayWithTheirPart(_ body: String, facts: PacketFacts, input: LogicJSON) -> Bool {
  let draft = normalizedWords(body)
  let source = draft as NSString
  let fullRange = NSRange(location: 0, length: source.length)
  let ends = sentenceEnd.matches(in: draft, range: fullRange).map { $0.range.location }
  let labels = (input["parts"]?.array ?? []).compactMap(\.text) + facts.missing.map(\.label)
  let parts = Set(labels.map { normalizedWords($0).trimmingCharacters(in: .whitespacesAndNewlines) })
    .filter { !$0.isEmpty }.map { (name: $0, pattern: partNamePattern($0)) }

  for mark in input["marks"]?.array ?? [] {
    guard let text = mark["text"]?.text else { continue }
    let normalized = normalizedWords(text)
    let words = trailingStops.stringByReplacingMatches(
      in: normalized, range: NSRange(normalized.startIndex..., in: normalized), withTemplate: ""
    ).trimmingCharacters(in: .whitespacesAndNewlines)
    guard !words.isEmpty else { continue }
    let own = normalizedWords(mark["part"]?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    var offset = 0
    while offset < source.length {
      let search = NSRange(location: offset, length: source.length - offset)
      let found = source.range(of: words, options: .literal, range: search)
      guard found.location != NSNotFound else { break }
      offset = NSMaxRange(found)
      let start = (ends.last { $0 < found.location } ?? -1) + 1
      let end = ends.first { $0 >= offset } ?? source.length
      // The copied mark may itself contain a part name or the word "missing".
      let rest = source.substring(with: NSRange(location: start, length: found.location - start))
        + " " + source.substring(with: NSRange(location: offset, length: end - offset))
      if missingWord.hasMatch(in: rest) || parts.contains(where: { $0.name != own && $0.pattern.hasMatch(in: rest) }) {
        return false
      }
    }
  }
  return true
}

private func fillSlots(_ body: String, slots: [String: String]) -> String? {
  var filledNames: Set<String> = []
  let filled = replace(slotPattern, in: body) { name in
    guard requiredSlots.contains(name), let value = slots[name], !LogicText.isBlank(value) else { return nil }
    filledNames.insert(name)
    return value
  }
  return filledNames == requiredSlots && !braces.hasMatch(in: filled) ? filled : nil
}

private func builtinPacket(_ facts: PacketFacts, slots: [String: String], words: [String: String]) -> String {
  func word(_ key: String) -> String { words[key] ?? key }
  func safeValue(_ slot: String, fallback: String) -> String {
    guard let value = slots[slot], !LogicText.isBlank(value), !braces.hasMatch(in: value) else {
      return word(fallback)
    }
    return value
  }
  let titleSlots = [
    "SHOP": safeValue("SHOP", fallback: "packet.shop_fallback"),
    "DATE": safeValue("DATE", fallback: "packet.date_fallback"),
  ]
  let title = replace(slotPattern, in: word("packet.template")) { titleSlots[$0] }
  let counts = replace(templatePattern, in: word("packet.counts")) { name in
    switch name {
    case "expected": String(facts.counts.expected)
    case "out": String(facts.counts.out)
    case "back": String(facts.counts.back)
    default: nil
    }
  }
  let missing = facts.missing.map { item in
    let values = ["label": item.label, "n": String(item.missing)]
    return replace(templatePattern, in: word("packet.missing")) { values[$0] }
  }
  let marks = facts.marks.map { mark in
    let values = ["status": words["packet.status.\(mark.status)"], "text": mark.text]
    return replace(templatePattern, in: word("packet.mark")) { values[$0] ?? nil }
  }
  return ([title, counts] + missing + marks).joined(separator: "\n")
}

private func matches(_ pattern: NSRegularExpression, in text: String) -> [String] {
  let source = text as NSString
  return pattern.matches(in: text, range: NSRange(location: 0, length: source.length))
    .map { source.substring(with: $0.range) }
}

private func replace(_ pattern: NSRegularExpression, in text: String, with value: (String) -> String?) -> String {
  let source = text as NSString
  let result = NSMutableString(string: text)
  let replacements = pattern.matches(in: text, range: NSRange(location: 0, length: source.length)).compactMap { match in
    value(source.substring(with: match.range(at: 1))).map { (match.range, $0) }
  }
  for (range, replacement) in replacements.reversed() {
    result.replaceCharacters(in: range, with: replacement)
  }
  return String(result)
}
