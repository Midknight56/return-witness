import Foundation

enum Dates {
  static func stamp(_ now: Date = .now) -> String {
    let format = ISO8601DateFormatter()
    format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return format.string(from: now)
  }

  static func instant(_ iso: String) -> Date? {
    let format = ISO8601DateFormatter()
    format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = format.date(from: iso) { return date }
    format.formatOptions = [.withInternetDateTime]
    return format.date(from: iso)
  }

  static func saved(_ iso: String) -> String {
    guard let date = instant(iso) else { return medium(iso) }
    return DateFormatter.localizedString(from: date, dateStyle: .medium, timeStyle: .none)
  }

  static func today(_ now: Date = .now) -> String {
    dateFormatter().string(from: now)
  }

  static func newId() -> String { UUID().uuidString.lowercased() }

  static func medium(_ iso: String, locale: Locale = .current) -> String {
    let format = dateFormatter()
    guard let date = format.date(from: iso), format.string(from: date) == iso else { return iso }
    format.locale = locale
    format.dateStyle = .medium
    return format.string(from: date)
  }

  static func clock(_ date: Date) -> String {
    DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short)
  }

  private static func dateFormatter() -> DateFormatter {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.timeZone = TimeZone(secondsFromGMT: 0)
    format.dateFormat = "yyyy-MM-dd"
    return format
  }
}
