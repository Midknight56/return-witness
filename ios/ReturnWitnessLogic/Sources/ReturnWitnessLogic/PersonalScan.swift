import Foundation

public enum PersonalReason: String, Sendable { case value, email, phone }

enum LogicText {
  // The whitespace set used by JavaScript trim and regular expressions.
  static let space = #"\u0009-\u000D\u0020\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF"#
  private static let blank = try! NSRegularExpression(pattern: "\\A[\(space)]*\\z")
  private static let edges = try! NSRegularExpression(pattern: "\\A[\(space)]+|[\(space)]+\\z")
  private static let words = try! NSRegularExpression(pattern: "[^\(space)]+")

  static func isBlank(_ text: String) -> Bool { blank.hasMatch(in: text) }

  static func trim(_ text: String) -> String {
    edges.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
  }

  static func wordCount(_ text: String) -> Int {
    words.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
  }
}

extension NSRegularExpression {
  func hasMatch(in text: String) -> Bool {
    firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
  }
}

private let email = try! NSRegularExpression(pattern: #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#)
private let phone = try! NSRegularExpression(pattern: "\\+?[0-9](?:[\(LogicText.space).()\\-]*[0-9]){9,}")

public func personalReason(_ text: String, denyList: [String]) -> PersonalReason? {
  let lower = text.lowercased()
  for entry in denyList {
    let value = LogicText.trim(entry).lowercased()
    if !value.isEmpty, lower.range(of: value, options: .literal) != nil { return .value }
  }
  if email.hasMatch(in: text) { return .email }
  if phone.hasMatch(in: text) { return .phone }
  return nil
}

public func personalHit(_ text: String, denyList: [String]) -> Bool {
  personalReason(text, denyList: denyList) != nil
}
