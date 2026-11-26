import Foundation

public struct PacketResult: Sendable, Equatable {
  public enum Source: String, Sendable { case model, builtin }
  public enum Refusal: String, Sendable { case schema, wording }
  public let body: String
  public let source: Source
  public let reason: Refusal?
}

struct WritingRules: Decodable, Sendable {
  let maxWords: Int
  let words: Set<String>

  func allowsClosing(_ closing: String) -> Bool {
    guard closing.hasSuffix(".") else { return false }
    let tokens = closing.dropLast().split(separator: " ", omittingEmptySubsequences: false)
    return tokens.starts(with: ["Thank", "you"]) && tokens.count <= maxWords && tokens.allSatisfy { word in
      word.utf8.allSatisfy { (65...90).contains($0) || (97...122).contains($0) }
        && words.contains(word.lowercased())
    }
  }
}

extension AIChecks {
  public func checkF5(
    _ answer: LogicJSON, facts input: LogicJSON, slots: [String: String], words: [String: String],
    skippedLines: [String] = []
  ) throws -> PacketResult {
    let basic = try builtinPacket(PacketFacts(input), slots: slots, words: words, skippedLines: skippedLines)
    func fallback(_ reason: PacketResult.Refusal) -> PacketResult {
      PacketResult(body: basic, source: .builtin, reason: reason)
    }

    guard schemas.isValid(answer, schema: "ai/f5_packet.schema.json"), let body = answer["body"]?.text,
          !LogicText.isBlank(body) else { return fallback(.schema) }
    let closing = LogicText.trim(body)
    guard writing.allowsClosing(closing) else { return fallback(.wording) }
    return PacketResult(body: basic + "\n" + closing, source: .model, reason: nil)
  }
}

private let slotPattern = try! NSRegularExpression(pattern: #"\{\{([^{}]*)\}\}"#)
private let braces = try! NSRegularExpression(pattern: #"\{\{|\}\}"#)
private let templatePattern = try! NSRegularExpression(pattern: #"\{([a-z]+)\}"#)

private func builtinPacket(
  _ facts: PacketFacts, slots: [String: String], words: [String: String], skippedLines: [String]
) -> String {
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
  return ([title, counts] + missing + skippedLines + marks).joined(separator: "\n")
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
