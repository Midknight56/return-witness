import Foundation

/// Checks the schema keywords used by Return Witness domain records and answers.
public struct DomainSchemas: Sendable {
  private static let keywords: Set<String> = [
    "$schema", "$id", "$ref", "$defs", "description",
    "type", "enum", "const", "anyOf", "if", "then",
    "minimum", "maximum", "minLength", "maxLength", "pattern",
    "minItems", "maxItems", "uniqueItems", "items", "required", "properties", "additionalProperties",
  ]

  private static let files = [
    "domain_enums.json", "settings.schema.json", "kit.schema.json", "rental.schema.json",
    "observation.schema.json", "mark.schema.json", "revision.schema.json",
    "ai/f1_picture.schema.json", "ai/f2_note_marks.schema.json", "ai/f3_compare_part.schema.json",
    "ai/f4_compare_kit.schema.json", "ai/f5_packet.schema.json",
  ]

  private var schemas: [String: LogicJSON]

  public init(shared: URL) throws {
    let folder = shared.appending(path: "schemas")
    schemas = try Dictionary(uniqueKeysWithValues: Self.files.map { file in
      let data = try Data(contentsOf: folder.appending(path: file))
      return (file, try JSONDecoder().decode(LogicJSON.self, from: data))
    })
  }

  public func isValid(_ value: LogicJSON, schema: String) -> Bool {
    guard let rule = schemas[schema] else { return false }
    return check(value, rule: rule, file: schema)
  }

  mutating func replaceLimit(_ value: Int, file: String, path: [String]) throws {
    guard let schema = schemas[file] else { throw LogicError.invalidRuleTable }
    schemas[file] = try replacingLimit(in: schema, value: value, path: path[...])
  }

  private func replacingLimit(in schema: LogicJSON, value: Int, path: ArraySlice<String>) throws -> LogicJSON {
    guard let key = path.first else { return .number(Double(value)) }
    guard var object = schema.object, let child = object[key] else { throw LogicError.invalidRuleTable }
    object[key] = try replacingLimit(in: child, value: value, path: path.dropFirst())
    return .object(object)
  }

  private func check(_ value: LogicJSON, rule: LogicJSON, file: String) -> Bool {
    if case let .bool(allowed) = rule { return allowed }
    guard let fields = rule.object, Self.keywords.isSuperset(of: fields.keys) else { return false }
    if let ref = fields["$ref"]?.text {
      guard let (path, target) = resolve(ref, from: file), check(value, rule: target, file: path) else {
        return false
      }
    }
    if let type = fields["type"]?.text, !matchesType(value, type) { return false }
    if let allowed = fields["enum"]?.array, !allowed.contains(value) { return false }
    if let constant = fields["const"], constant != value { return false }
    if let alternatives = fields["anyOf"]?.array,
       !alternatives.contains(where: { check(value, rule: $0, file: file) }) { return false }
    if let condition = fields["if"], check(value, rule: condition, file: file),
       let consequence = fields["then"], !check(value, rule: consequence, file: file) { return false }

    switch value {
    case let .string(text):
      guard within(Double(text.unicodeScalars.count), min: fields["minLength"], max: fields["maxLength"]) else { return false }
      if let pattern = fields["pattern"]?.text {
        // The shared id and stamp patterns use an absolute end anchor.
        let anchored = pattern.hasSuffix("$") ? String(pattern.dropLast()) + #"\z"# : pattern
        guard let regex = try? NSRegularExpression(pattern: anchored), regex.hasMatch(in: text) else { return false }
      }
    case let .number(number):
      return within(number, min: fields["minimum"], max: fields["maximum"])
    case let .array(items):
      guard within(Double(items.count), min: fields["minItems"], max: fields["maxItems"]) else { return false }
      if fields["uniqueItems"] == .bool(true),
         items.indices.contains(where: { items[..<$0].contains(items[$0]) }) { return false }
      if let item = fields["items"] { return items.allSatisfy { check($0, rule: item, file: file) } }
    case let .object(object):
      let properties = fields["properties"]?.object ?? [:]
      if let required = fields["required"]?.array,
         !required.allSatisfy({ key in key.text.map { object[$0] != nil } ?? false }) { return false }
      return object.allSatisfy { key, value in
        guard let property = properties[key] ?? fields["additionalProperties"] else { return true }
        return check(value, rule: property, file: file)
      }
    case .bool, .null: break
    }
    return true
  }

  private func matchesType(_ value: LogicJSON, _ type: String) -> Bool {
    switch (type, value) {
    case ("null", .null), ("boolean", .bool), ("string", .string), ("number", .number),
         ("array", .array), ("object", .object):
      return true
    case let ("integer", .number(n)):
      return n.isFinite && n.rounded(.towardZero) == n
    default:
      return false
    }
  }

  private func within(_ value: Double, min: LogicJSON?, max: LogicJSON?) -> Bool {
    value >= (min?.number ?? -.infinity) && value <= (max?.number ?? .infinity)
  }

  private func resolve(_ reference: String, from file: String) -> (String, LogicJSON)? {
    let parts = reference.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
    guard let name = parts.first else { return nil }
    let root = URL(fileURLWithPath: "/" + file).deletingLastPathComponent()
    let path = name.isEmpty ? file : String(root.appending(path: String(name)).standardizedFileURL.path.dropFirst())
    guard var node = schemas[path] else { return nil }
    if parts.count > 1 {
      for token in parts[1].split(separator: "/", omittingEmptySubsequences: false).dropFirst() {
        let key = token.replacingOccurrences(of: "~1", with: "/").replacingOccurrences(of: "~0", with: "~")
        if let property = node[key] {
          node = property
        } else if let index = Int(key), let items = node.array, items.indices.contains(index) {
          node = items[index]
        } else {
          return nil
        }
      }
    }
    return (path, node)
  }
}
