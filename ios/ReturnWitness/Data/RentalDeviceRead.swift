import Foundation
import FoundationModels
import HybridKit
import ReturnWitnessLogic

extension AppModel {
  func readCheckedOnDevice<T: Generable>(
    _ spec: FeatureSpec, text: String, generating type: T.Type,
    ignoreOmitted: @escaping @Sendable (String) -> Bool = { _ in false },
    check: @escaping @Sendable (LogicJSON, Bool) -> LogicJSON?
  ) async -> RentalAnswer? {
    let owner = rentalOwner
    let shop = workspace?.createdAt
    guard let feature = RentalFeature(rawValue: spec.id) else { return nil }
    let file = URL(fileURLWithPath: feature.schema).lastPathComponent
    guard let list = feature.deviceRepairList, let strict = guards[file],
          let shape = RentalDeviceRead(strict, allowMissingMarkKind: feature == .noteMarks),
          await deviceReadReady(), owner == rentalOwner, shop == workspace?.createdAt else { return nil }
    let checks = rentalAI.checks
    let read: @Sendable (JSONValue) -> LogicJSON? = { value in
      shape.fields(value, pictureChecks: feature == .picture ? checks : nil)
    }
    let rule = "Use the requested fields and copy evidence exactly." // words-ok: model instruction
    func run(_ prompt: String) async -> Answer<JSONValue>? {
      await ai.router.runChecked(spec.onlyOnDevice, prompt: prompt, schema: shape.guardFile, check: { value in
        if let raw = read(value), check(raw, false) != nil { return .pass }
        return .reject(reason: "schema", rule: rule)
      }).answer
    }

    let assess: @Sendable (JSONValue, [LeftOut]?) -> RentalDeviceRead.Checked? = { json, leftOut in
      guard let raw = read(json) else { return nil }
      let blank = shape.hasBlankField(raw)
      guard let leftOut else {
        guard strict.isValid(json), !blank,
              let value = check(raw, true), value["proposal"] != .null else { return nil }
        return .init(value: value)
      }

      // A reply with no usable evidence still gets the existing retry when its shape needed no repair.
      let neededRepair = blank || !leftOut.isEmpty
      guard let value = check(raw, !neededRepair) else { return nil }
      let field = feature == .comparePart ? "quote" : "text"
      let notices = shape.notices(raw, leftOut: leftOut, list: list, field: field,
                                  checked: feature == .picture ? nil : value[list]?.array, ignore: ignoreOmitted)
      guard value["proposal"] != .null || !notices.isEmpty else { return nil }
      return .init(value: value, notices: notices, blankLabel: feature == .picture && raw["label_text"] == .null)
    }

    func checked(_ answer: Answer<JSONValue>) -> RentalAnswer? {
      assess(answer.value, answer.leftOut)?.rentalAnswer(answer)
    }

    let assessGuided: @Sendable (T) -> RentalDeviceRead.Checked? = { answer in
      guard let json = try? JSONValue(json: answer.generatedContent.jsonString),
            let repair = try? shape.guardFile.salvageDeviceAnswer(json).get() else { return nil }
      return assess(repair.value, repair.leftOut)
    }
    var guidedSpec = spec
    guidedSpec.instructions = rentalAI.instructions(feature, guided: true)
    let guided = await ai.router.run(guidedSpec.onlyOnDevice, prompt: text, generating: type) { answer in
      assessGuided(answer) == nil ? .reject(reason: "schema", rule: rule) : .pass
    }

    var result: RentalAnswer?
    switch guided {
    case let .answer(answer):
      result = assessGuided(answer.value)?.rentalAnswer(answer)
    case let .failed(.badOutput, detail) where detail != rule:
      // A guide that failed to produce a typed answer can fall back to checked text.
      if !Task.isCancelled, owner == rentalOwner, shop == workspace?.createdAt, let answer = await run(text) {
        result = checked(answer)
        if result == nil, answer.source == .onDevice, !answer.retried, !Task.isCancelled,
           owner == rentalOwner, shop == workspace?.createdAt {
          result = await run(HybridRouter.retryLine(rule) + "\n\n" + text).flatMap(checked)
        }
      }
    case .failed:
      break
    }
    gateState = ai.gate.state
    await refreshLedger()
    guard !Task.isCancelled, owner == rentalOwner, shop == workspace?.createdAt else { return nil }
    return result
  }
}

private nonisolated struct RentalDeviceRead {
  struct Checked {
    let value: LogicJSON
    var notices: [String] = []
    var blankLabel = false

    @MainActor func rentalAnswer<T>(_ answer: Answer<T>) -> RentalAnswer {
      RentalAnswer(value: value, answer: answer, notices: notices, blankLabel: blankLabel)
    }
  }

  let guardFile: SchemaGuard
  private let names: [String]

  init?(_ strict: SchemaGuard, allowMissingMarkKind: Bool) {
    guard var schema = strict.schema.objectValue, var properties = schema["properties"]?.objectValue else { return nil }
    names = properties.keys.sorted()
    if allowMissingMarkKind, var marks = properties["marks"]?.objectValue,
       var item = marks["items"]?.objectValue, let required = item["required"]?.arrayValue {
      // Keep a row with no kind for review. A supplied kind still has to match the shared enum.
      item["required"] = .array(required.filter { $0 != .string("kind") })
      marks["items"] = .object(item)
      properties["marks"] = .object(marks)
    }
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
