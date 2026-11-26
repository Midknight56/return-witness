import Foundation
import HybridKit
import ReturnWitnessLogic

extension AppModel {
  func readCheckedOnDevice(
    _ feature: RentalFeature, text: String, ignoreOmitted: @escaping @Sendable (String) -> Bool = { _ in false },
    check: @escaping @Sendable (LogicJSON, Bool) -> LogicJSON?
  ) async -> RentalAnswer? {
    let owner = rentalOwner
    let shop = workspace?.createdAt
    let file = URL(fileURLWithPath: feature.schema).lastPathComponent
    guard let list = feature.deviceRepairList, let strict = guards[file], let shape = RentalDeviceRead(strict),
          await deviceReadReady(), owner == rentalOwner, shop == workspace?.createdAt else { return nil }
    let checks = rentalAI.checks
    let spec = featureSpec(feature, mode: .onlyOnDevice)
    let read: @Sendable (JSONValue) -> LogicJSON? = { value in
      shape.fields(value, pictureChecks: feature == .picture ? checks : nil)
    }
    let rule = "Use the requested fields and copy evidence exactly." // words-ok: model instruction
    func run(_ prompt: String) async -> Answer<JSONValue>? {
      await ai.router.runChecked(spec, prompt: prompt, schema: shape.guardFile, check: { value in
        if let raw = read(value), check(raw, false) != nil { return .pass }
        return .reject(reason: "schema", rule: rule)
      }).answer
    }

    func checked(_ answer: Answer<JSONValue>) -> RentalAnswer? {
      guard let raw = read(answer.value) else { return nil }
      let blank = shape.hasBlankField(raw)
      guard let leftOut = answer.leftOut else {
        guard strict.isValid(answer.value), !blank,
              let value = check(raw, true), value["proposal"] != .null else { return nil }
        return RentalAnswer(value: value, answer: answer)
      }

      // A reply with no usable evidence still gets the existing retry when its shape needed no repair.
      let neededRepair = blank || !leftOut.isEmpty
      guard let value = check(raw, !neededRepair) else { return nil }
      let field = feature == .comparePart ? "quote" : "text"
      let notices = shape.notices(raw, leftOut: leftOut, list: list, field: field,
                                  checked: feature == .picture ? nil : value[list]?.array, ignore: ignoreOmitted)
      guard value["proposal"] != .null || !notices.isEmpty else { return nil }
      return RentalAnswer(value: value, answer: answer, notices: notices,
                          blankLabel: feature == .picture && raw["label_text"] == .null)
    }

    var result: RentalAnswer?
    if let answer = await run(text) {
      result = checked(answer)
      if result == nil, answer.source == .onDevice, !answer.retried, !Task.isCancelled,
         owner == rentalOwner, shop == workspace?.createdAt {
        result = await run(HybridRouter.retryLine(rule) + "\n\n" + text).flatMap(checked)
      }
    }
    gateState = ai.gate.state
    await refreshLedger()
    guard !Task.isCancelled, owner == rentalOwner, shop == workspace?.createdAt else { return nil }
    return result
  }
}

private nonisolated struct RentalDeviceRead {
  let guardFile: SchemaGuard
  private let names: [String]

  init?(_ strict: SchemaGuard) {
    guard var schema = strict.schema.objectValue, let properties = schema["properties"]?.objectValue else { return nil }
    names = properties.keys.sorted()
    schema["properties"] = .object(properties.mapValues { definition in
      guard var field = definition.objectValue else { return definition }
      field["nullable"] = .bool(true)
      return .object(field)
    })
    // The one-field notes reply still requires a known field. That requirement also lets the kit wrap a bare list.
    if names.count > 1 { schema.removeValue(forKey: "required") }
    guardFile = SchemaGuard(schema: .object(schema), resolve: strict.resolve)
  }

  func fields(_ value: JSONValue, pictureChecks: AIChecks?) -> LogicJSON? {
    guard let raw = try? LogicJSON(json: value.serialized()), let fields = raw.object, !fields.isEmpty else { return nil }
    var result = Dictionary(uniqueKeysWithValues: names.map { ($0, fields[$0] ?? .null) })
    if let pictureChecks, let object = result["object"]?.text, !pictureChecks.pictureDescriptionFits(object) {
      result["object"] = .null
    }
    return .object(result)
  }

  func hasBlankField(_ raw: LogicJSON) -> Bool { names.contains { raw[$0] == .null } }

  func notices(_ raw: LogicJSON, leftOut: [LeftOut], list: String, field: String, checked: [LogicJSON]?,
               ignore: (String) -> Bool) -> [String] {
    let blank = hasBlankField(raw)
    let prefix = "/\(list)/"
    var notices = blank ? [S.t("reason.required_fields")] : []
    for item in leftOut where item.path.hasPrefix(prefix) {
      guard let position = Int(item.path.dropFirst(prefix.count)) else { continue }
      let name = item.raw[field]?.stringValue
      if name.map(ignore) != true { notices.append(omission(name, index: position)) }
    }
    if let checked, blank || !leftOut.isEmpty {
      let kept = Set(checked.compactMap { $0[field]?.text.map { Array($0.utf8) } })
      for (index, row) in (raw[list]?.array ?? []).enumerated() {
        guard let name = row[field]?.text, !ignore(name), !kept.contains(Array(name.utf8)) else { continue }
        notices.append(omission(name, index: index))
      }
    }
    return notices
  }

  private func omission(_ name: String?, index: Int) -> String {
    let text = name.map(plainAnswer)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let entry = text.isEmpty ? "\(S.t("reason.read_entry")) \(index + 1)" : text
    return "\(S.t("reason.read_left_out")) \(entry)"
  }
}
