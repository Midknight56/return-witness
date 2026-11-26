import Foundation

struct ComparisonWords: Decodable, Sendable {
  let filler: Set<String>
  let minTypoLetters: Int
  let numberWords: Set<String>
  let orderWords: Set<String>
  let distinctWords: Set<String>
  let noDamageQuotes: [String]

  private static let word = try! NSRegularExpression(
    pattern: #"[+\u2212-]?\p{N}+(?:[.,/\u2013-]\p{N}+)*|[\p{L}\p{M}\p{N}]+"#
  )
  private static let letters = try! NSRegularExpression(pattern: #"\A\p{L}+\z"#)
  private static let number = try! NSRegularExpression(pattern: #"\p{N}"#)
  private static let clauseBreak = try! NSRegularExpression(pattern: #"[,;.!?\n]"#)
  private static let trailingPunctuation = try! NSRegularExpression(pattern: #"[.!?]+$"#)
  private static let possession = try! NSRegularExpression(pattern: #"^(.+?)\b(?:has|have|had)\b(.+)$"#, options: .caseInsensitive)

  func saysNoDamage(_ quote: String) -> Bool {
    let words = contentWords(quote)
    return noDamageQuotes.contains { contentWords($0) == words }
  }

  func restates(_ before: String, _ quote: String) -> Bool {
    let left = contentWords(before)
    let right = contentWords(quote)
    if matches(left, right) { return true }
    // Rephrase only a single statement so a count, negation or mark stays with its part.
    guard orderWords.isDisjoint(with: left + right), ![before, quote].contains(where: hasMultipleClauses) else {
      return false
    }
    return matches(asLocation(before), right) || matches(left, asLocation(quote))
  }

  private func contentWords(_ text: String) -> [String] {
    let lower = text.lowercased() as NSString
    return Self.word.matches(in: lower as String, range: NSRange(location: 0, length: lower.length))
      .map { lower.substring(with: $0.range) }.filter { !filler.contains($0) }
  }

  private func hasMultipleClauses(_ text: String) -> Bool {
    let trimmed = LogicText.trim(text)
    let body = Self.trailingPunctuation.stringByReplacingMatches(
      in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed), withTemplate: ""
    )
    return Self.clauseBreak.hasMatch(in: body)
  }

  private func asLocation(_ text: String) -> [String] {
    guard let match = Self.possession.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return [] }
    let source = text as NSString
    return contentWords(source.substring(with: match.range(at: 2))) + ["on"]
      + contentWords(source.substring(with: match.range(at: 1)))
  }

  private func matches(_ left: [String], _ right: [String]) -> Bool {
    !left.isEmpty && left.count == right.count && zip(left, right).allSatisfy { first, second in
      first == second || (!requiresExactMatch(first) && !requiresExactMatch(second) && isTypo(first, second))
    }
  }

  private func requiresExactMatch(_ word: String) -> Bool {
    numberWords.contains(word) || orderWords.contains(word) || Self.number.hasMatch(in: word)
  }

  private func isTypo(_ first: String, _ second: String) -> Bool {
    guard !(distinctWords.contains(first) && distinctWords.contains(second)),
          first != second + "s", second != first + "s",
          Self.letters.hasMatch(in: first), Self.letters.hasMatch(in: second) else { return false }
    let left = Array(first.unicodeScalars)
    let right = Array(second.unicodeScalars)
    let (short, long) = left.count <= right.count ? (left, right) : (right, left)
    guard short.count >= minTypoLetters, long.count - short.count <= 1 else { return false }
    guard let index = short.indices.first(where: { short[$0] != long[$0] }) else { return true }
    let from = short.count == long.count ? index + 1 : index
    return short.dropFirst(from).elementsEqual(long.dropFirst(index + 1))
  }
}
