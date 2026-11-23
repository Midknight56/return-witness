import Foundation

public struct DomainCollectionConfig: Sendable, Equatable {
  public let schema: String
  public let parent: [String]?
  public let derived: [String]?
}

private let recordIdPattern = try! NSRegularExpression(pattern: #"\A[A-Za-z0-9_-]{1,64}\z"#)
private let collectionName = try! NSRegularExpression(pattern: #"\A[a-z][a-z_]{0,31}\z"#)
private let schemaName = try! NSRegularExpression(pattern: #"\A(?:[A-Za-z0-9_-]+/)*[A-Za-z0-9_.-]+\.schema\.json\z"#)

public func isRecordId(_ text: String) -> Bool { recordIdPattern.hasMatch(in: text) }

public func checkCollectionsTable(_ table: LogicJSON, privateFields: LogicJSON) throws -> [String: DomainCollectionConfig] {
  guard let table = table.object, let privateNames = try? names(privateFields) else {
    throw LogicError.invalidCollectionsTable
  }
  var collections: [String: DomainCollectionConfig] = [:]
  for (name, entry) in table {
    guard collectionName.hasMatch(in: name), name != "jobs", name != "workspace",
          let schema = entry["schema"]?.text, schemaName.hasMatch(in: schema) else {
      throw LogicError.invalidCollection
    }
    let parent = try entry["parent"].map(names)
    let derived = try entry["derived"].map(names)
    guard parent?.isEmpty != true else { throw LogicError.invalidCollection }
    if let derived, !Set(derived.map { Array($0.utf8) }).isDisjoint(with: privateNames.map({ Array($0.utf8) })) {
      throw LogicError.privateDerivedField
    }
    collections[name] = DomainCollectionConfig(schema: schema, parent: parent, derived: derived)
  }
  for entry in collections.values {
    for parent in entry.parent ?? [] {
      guard let root = collections[parent], root.parent == nil else { throw LogicError.invalidCollectionParent }
    }
  }
  return collections
}

private func names(_ value: LogicJSON) throws -> [String] {
  guard let array = value.array else { throw LogicError.invalidCollection }
  let names = array.compactMap(\.text)
  guard names.count == array.count, names.allSatisfy({ !$0.isEmpty }),
        Set(names.map({ Array($0.utf8) })).count == names.count else { throw LogicError.invalidCollection }
  return names
}
