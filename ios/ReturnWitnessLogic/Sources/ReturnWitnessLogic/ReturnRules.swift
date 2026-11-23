import Foundation

public enum LogicError: Error, Equatable {
  case invalidRuleTable, invalidModelTable, invalidCloudBody, invalidCollectionsTable, invalidCollection
  case invalidCollectionParent, privateDerivedField, duplicateTableEntry, invalidConfirmedText
  case invalidKitName, invalidKitVersionOrRevision, invalidObservationRevision
  case pictureConsent, invalidConfirmedCount, kitVersionMismatch, invalidPartCount, invalidPartQuantity, markNeedsPerson
}

public struct ReturnRules: Sendable {
  public enum Limit: String, CaseIterable, Sendable {
    case marksMax = "marks_max"
    case partCountMin = "part_count_min"
    case partCountMax = "part_count_max"
    case partQtyMin = "part_qty_min"
    case partQtyMax = "part_qty_max"
    case closeReasonMin = "close_reason_min"
    case closeReasonMax = "close_reason_max"
    case kitNameMin = "kit_name_min"
    case kitNameMax = "kit_name_max"
    case kitVersionMax = "kit_version_max"
    case kitRevisionMin = "kit_revision_min"
    case kitRevisionMax = "kit_revision_max"
    case observationRevisionMax = "observation_revision_max"
    case confirmedLabelMax = "confirmed_label_max"
    case confirmedNoteMax = "confirmed_note_max"
    case confirmedCountMin = "confirmed_count_min"
    case confirmedCountMax = "confirmed_count_max"
  }

  private let limits: [Limit: Int]

  public init(shared: URL) throws {
    limits = try readLimits(Limit.self, from: shared.appending(path: "rules/return_rules.json"))
  }

  public subscript(_ limit: Limit) -> Int { limits[limit]! }
}

func readLimits<Limit: CaseIterable & RawRepresentable & Hashable>(
  _ type: Limit.Type, from url: URL
) throws -> [Limit: Int] where Limit.RawValue == String {
  let rows = try JSONDecoder().decode([String: RuleRow].self, from: Data(contentsOf: url))
  return try Dictionary(uniqueKeysWithValues: Limit.allCases.map { limit in
    guard let row = rows[limit.rawValue], row.value >= 0, !row.source.isEmpty,
          !LogicText.isBlank(row.source) else { throw LogicError.invalidRuleTable }
    return (limit, row.value)
  })
}

private struct RuleRow: Decodable {
  let value: Int
  let source: String
}
