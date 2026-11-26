import Foundation

struct ComparisonWords: Decodable, Sendable {
  let filler: Set<String>
  let minTypoLetters: Int
  let numberWords: Set<String>
  let orderWords: Set<String>
  let distinctWords: Set<String>
  let noDamageQuotes: [String]
  let emptyLabels: [String]
  let emptyDescriptions: [String]
  let deviceNoDamageQuotes: Set<String>
  let deviceNoDamagePatterns: [String]
  let scratchWords: Set<String>
  let deviceReturnPattern: String
  let deviceReturnExclusion: String
  let unchangedPhrases: [String]

  private static let word = try! NSRegularExpression(
    pattern: #"[+\u2212-]?\p{N}+(?:[.,/\u2013-]\p{N}+)*|[\p{L}\p{M}\p{N}]+"#
  )
  private static let letters = try! NSRegularExpression(pattern: #"\A\p{L}+\z"#)
  private static let placeholderWord = try! NSRegularExpression(pattern: #"[\p{L}\p{M}\p{N}]+"#)
  private static let number = try! NSRegularExpression(pattern: #"\p{N}"#)
  private static let clauseBreak = try! NSRegularExpression(pattern: #"[,;.!?\n]"#)
  private static let trailingPunctuation = try! NSRegularExpression(pattern: #"[.!?]+$"#)
  private static let possession = try! NSRegularExpression(pattern: #"^(.+?)\b(?:has|have|had)\b(.+)$"#, options: .caseInsensitive)

  func saysNoDamage(_ quote: String) -> Bool {
    let words = contentWords(quote)
    return noDamageQuotes.contains { contentWords($0) == words }
  }

  func damageKind(in notePart: String) -> String? {
    let words = Set(contentWords(notePart))
    if !words.isDisjoint(with: ["cracked", "cracks"]) { return "crack" }
    if !words.isDisjoint(with: ["scratched", "scratches", "scratch"]) { return "scratch" }
    let damageWords: Set<String> = ["broken", "breaks", "cracked", "cracks", "torn", "tears", "bent", "bends", "scratched", "scratches", "scratch"]
    return words.isDisjoint(with: damageWords) ? nil : "other"
  }

  func onlyNoDamageClauses(_ quote: String) -> Bool {
    let source = quote as NSString
    let range = NSRange(location: 0, length: source.length)
    let separated = Self.clauseBreak.stringByReplacingMatches(in: quote, range: range, withTemplate: "\n")
    let clauses = separated.split(separator: "\n").map { LogicText.trim(String($0)) }.filter { !$0.isEmpty }
    return !clauses.isEmpty && clauses.allSatisfy { saysNoDamage($0) || saysNoDeviceDamage($0) }
  }

  func saysNoDeviceDamage(_ quote: String) -> Bool {
    let normalized = LogicText.trim(quote).lowercased()
      .replacingOccurrences(of: "’", with: "'")
      .replacingOccurrences(of: #"[.!?]+$"#, with: "", options: .regularExpression)
      .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    return deviceNoDamageQuotes.contains(normalized) || deviceNoDamagePatterns.contains {
      normalized.range(of: "^(?:\($0))$", options: .regularExpression) != nil
    }
  }

  func namesScratch(_ quote: String) -> Bool {
    !scratchWords.isDisjoint(with: contentWords(quote.precomposedStringWithCanonicalMapping))
  }

  func singleDamageKind(in quote: String) -> MarkKind? {
    let kinds: [MarkKind] = contentWords(quote.precomposedStringWithCanonicalMapping).compactMap { word in
      switch word {
      case "dent", "dents", "dented": return .dent
      case "crack", "cracks", "cracked": return .crack
      case "missing": return .missingPiece
      case "dirt", "dirty", "stain", "stained", "sand": return .dirt
      default: return scratchWords.contains(word) ? .scratch : nil
      }
    }
    return kinds.count == 1 ? kinds[0] : nil
  }

  func onlyReportsReturn(_ quote: String) -> Bool {
    let words = LogicText.trim(quote).lowercased()
      .replacingOccurrences(of: #"[.!?]+$"#, with: "", options: .regularExpression)
      .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    return words.range(of: "^(?:\(deviceReturnPattern))$", options: .regularExpression) != nil
      && words.range(of: deviceReturnExclusion, options: .regularExpression) == nil
      && !namesScratch(words)
  }

  func explicitlyRestates(_ before: String, _ quote: String) -> Bool {
    let trimmed = LogicText.trim(quote)
    let phrase = "(?:" + unchangedPhrases.joined(separator: "|") + ")"
    let separator = #"[\s,;:.!?]+"#
    let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
    guard let marker = trimmed.range(of: "^\(phrase)\(separator)", options: options)
      ?? trimmed.range(of: "\(separator)\(phrase)[.!?]*$", options: options) else { return false }
    var remainder = trimmed
    remainder.removeSubrange(marker)
    return restates(before, remainder, allowTypo: false)
  }

  func pictureText(_ text: String, label: Bool) -> String {
    func normalized(_ value: String) -> [String] {
      Self.words(in: value, matching: Self.placeholderWord)
    }
    let words = normalized(text)
    let placeholders = label ? emptyLabels : emptyDescriptions
    return words.isEmpty || placeholders.contains { normalized($0) == words } ? "" : text
  }

  func namesPart(_ label: String, in noteWords: [String], allowTypo: Bool) -> Bool {
    contentWords(label).contains { part in
      noteWords.contains { part == $0 || (allowTypo && oneLetterApart(part, $0)) }
    }
  }

  func restates(_ before: String, _ quote: String, allowTypo: Bool = true) -> Bool {
    let left = contentWords(before)
    let right = contentWords(quote)
    if matches(left, right, allowTypo: allowTypo) { return true }
    // Rephrase only a single statement so a count, negation or mark stays with its part.
    guard orderWords.isDisjoint(with: left + right), ![before, quote].contains(where: hasMultipleClauses) else {
      return false
    }
    return matches(asLocation(before), right, allowTypo: allowTypo)
      || matches(left, asLocation(quote), allowTypo: allowTypo)
  }

  func contentWords(_ text: String) -> [String] {
    Self.words(in: text, matching: Self.word).filter { !filler.contains($0) }
  }

  private static func words(in text: String, matching pattern: NSRegularExpression) -> [String] {
    let lower = text.lowercased() as NSString
    return pattern.matches(in: lower as String, range: NSRange(location: 0, length: lower.length))
      .map { lower.substring(with: $0.range) }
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

  private func matches(_ left: [String], _ right: [String], allowTypo: Bool) -> Bool {
    !left.isEmpty && left.count == right.count && zip(left, right).allSatisfy { first, second in
      first == second || (allowTypo && !requiresExactMatch(first) && !requiresExactMatch(second) && isTypo(first, second))
    }
  }

  private func requiresExactMatch(_ word: String) -> Bool {
    numberWords.contains(word) || orderWords.contains(word) || Self.number.hasMatch(in: word)
  }

  private func isTypo(_ first: String, _ second: String) -> Bool {
    guard !(distinctWords.contains(first) && distinctWords.contains(second)),
          first != second + "s", second != first + "s" else { return false }
    return oneLetterApart(first, second)
  }

  private func oneLetterApart(_ first: String, _ second: String) -> Bool {
    guard Self.letters.hasMatch(in: first), Self.letters.hasMatch(in: second) else { return false }
    let left = Array(first.unicodeScalars)
    let right = Array(second.unicodeScalars)
    let (short, long) = left.count <= right.count ? (left, right) : (right, left)
    guard short.count >= minTypoLetters, long.count - short.count <= 1 else { return false }
    guard let index = short.indices.first(where: { short[$0] != long[$0] }) else { return true }
    let from = short.count == long.count ? index + 1 : index
    return short.dropFirst(from).elementsEqual(long.dropFirst(index + 1))
  }
}
