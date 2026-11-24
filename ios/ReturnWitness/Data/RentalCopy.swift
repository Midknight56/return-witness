import Foundation
import HybridKit

extension AppModel {
  var rentalStoreKinds: [String] { syncTable.top + ["blobs"] }

  func rentalCopy() -> JSONValue? {
    let records = appRows()
    let blobs = store.records.filter { $0.key.hasPrefix("blobs/") }
    guard !records.isEmpty || !blobs.isEmpty else { return nil }
    let evidence = Dictionary(uniqueKeysWithValues: blobs.map { (String($0.key.dropFirst("blobs/".count)), $0.value) })
    let body = JSONValue.object(["records": .object(records), "evidence": .object(evidence)])
    return .object(["body": body, "sha256": .string(Self.sha(body.serialized()))])
  }

  func rentalCopyRows(_ copy: JSONValue) throws -> [(kind: String, id: String, value: JSONValue)] {
    guard let rental = copy["rental"] else { return [] }
    guard let body = rental["body"], rental["sha256"]?.stringValue == Self.sha(body.serialized()),
          let records = body["records"]?.objectValue, let evidence = body["evidence"]?.objectValue else {
      throw RestoreFailure.bad
    }
    var rows: [(kind: String, id: String, value: JSONValue)] = []
    for path in records.keys.sorted() {
      let record = records[path]!
      guard let row = storeRow(path), row.kind != "workspace", record["id"]?.stringValue == row.id,
            store.passes(Self.schemaOf(syncTable)(row.kind), record) else { throw RestoreFailure.bad }
      let segments = row.kind.split(separator: "/")
      if segments.count == 3 {
        guard records["\(Self.workspacePath)/\(segments[0])/\(segments[1])"] != nil,
              record["rental_id"]?.stringValue == String(segments[1]) else { throw RestoreFailure.bad }
      }
      rows.append((row.kind, row.id, record))
    }
    for (key, image) in evidence {
      guard Evidence.validKey(key), let type = image["type"]?.stringValue,
            type == "image/png" || (type == "image/jpeg" && key.hasPrefix("picture:")),
            let string = image["base64"]?.stringValue, string.utf8.count <= (Evidence.maxBytes + 2) / 3 * 4,
            let data = Data(base64Encoded: string), (1...Evidence.maxBytes).contains(data.count)
      else { throw RestoreFailure.bad }
      rows.append(("blobs", key, image))
    }
    return rows
  }
}
