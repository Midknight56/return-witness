import Foundation

public enum TourCard: Int, Sendable { case first = 1, second, third }

public func joinTables<T>(_ shell: [String: T], _ app: [String: T]) throws -> [String: T] {
  try shell.merging(app) { _, _ in throw LogicError.duplicateTableEntry }
}

public func pickTourCopy(
  shell: [String: String], app: [String: String], card: TourCard, hasModel: Bool = false
) -> (title: String, line: String) {
  let key = "tour.\(card.rawValue)"
  let title = app["app.\(key).title"] ?? shell["\(key).title"] ?? "\(key).title"
  let lineKey = "\(key).line"
  if card == .second {
    let specificKey = hasModel ? "tour.2.line_model" : "tour.2.line_none"
    return (title, app["app.\(specificKey)"] ?? app["app.\(lineKey)"] ?? shell[specificKey] ?? specificKey)
  }
  return (title, app["app.\(lineKey)"] ?? shell[lineKey] ?? lineKey)
}

public func joinWorkspaceSchemas(_ shell: LogicJSON, _ app: LogicJSON) throws -> LogicJSON {
  // Keep app properties in their own file so relative schema references keep their meaning.
  var joined = shell.object ?? [:]
  let properties = (app["properties"]?.object ?? [:]).mapKeysToWorkspaceReferences()
  joined["properties"] = .object(try joinTables(shell["properties"]?.object ?? [:], properties))
  joined["required"] = .array((shell["required"]?.array ?? []) + (app["required"]?.array ?? []))
  joined["additionalProperties"] = .bool(false)
  return .object(joined)
}

private extension Dictionary where Key == String, Value == LogicJSON {
  func mapKeysToWorkspaceReferences() -> Self {
    Dictionary(uniqueKeysWithValues: keys.map { key in
      let pointer = key.replacingOccurrences(of: "~", with: "~0").replacingOccurrences(of: "/", with: "~1")
      return (key, .object(["$ref": .string("workspace_fields.schema.json#/properties/\(pointer)")]))
    })
  }
}
