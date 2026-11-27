import Foundation
import FoundationModels
import HybridKit
import ReturnWitnessLogic
import Vision

nonisolated enum RentalFeature: String, CaseIterable {
  case picture = "f1_picture"
  case noteMarks = "f2_note_marks"
  case comparePart = "f3_compare_part"
  case compareKit = "f4_compare_kit"
  case packet = "f5_packet"

  var mode: InferenceMode {
    switch self {
    case .picture, .noteMarks, .comparePart: .preferOnDevice
    case .compareKit: .onlyInCloud
    case .packet: .preferInCloud
    }
  }

  var deviceRepairList: String? {
    switch self {
    case .picture, .noteMarks: "marks"
    case .comparePart: "changes"
    case .compareKit, .packet: nil
    }
  }

  var modelKey: String { self == .packet ? ModelLists.heavyKey : ModelLists.lightKey }
  var schema: String { "ai/\(rawValue).schema.json" }
}

struct RentalAI {
  let checks: AIChecks
  let schemas: DomainSchemas
  let markTextLimit: Int
  private let prompts: [RentalFeature: String]
  private let devicePicturePrompt: String
  private let schemaText: [RentalFeature: String]

  init(shared: URL) throws {
    checks = try AIChecks(shared: shared)
    schemas = try DomainSchemas(shared: shared)
    func read(_ file: String) throws -> LogicJSON {
      try LogicJSON(json: String(contentsOf: shared.appending(path: file), encoding: .utf8))
    }
    let rules = try read("rules/ai_rules.json")
    guard let limit = rules["mark_text_max_length"]?["value"]?.integer else { throw LogicError.invalidRuleTable }
    markTextLimit = limit
    func readPrompt(_ file: String) throws -> String {
      try String(contentsOf: shared.appending(path: "prompts/\(file).txt"), encoding: .utf8)
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    devicePicturePrompt = try readPrompt("f1_device_picture")
    prompts = try Dictionary(uniqueKeysWithValues: RentalFeature.allCases.map { feature in
      let file = switch feature {
      case .comparePart: "f3_compare"
      case .packet: "f5_closing"
      default: feature.rawValue
      }
      return (feature, try readPrompt(file))
    })
    var documents = ["domain_enums.json": try read("schemas/domain_enums.json")]
    for feature in RentalFeature.allCases {
      documents[URL(fileURLWithPath: feature.schema).lastPathComponent] = try read("schemas/\(feature.schema)")
    }
    schemaText = try Dictionary(uniqueKeysWithValues: RentalFeature.allCases.map { feature in
      let file = URL(fileURLWithPath: feature.schema).lastPathComponent
      return (feature, try Self.inline(documents[file]!, in: file, documents: documents).jsonText())
    })
  }

  private static func inline(_ value: LogicJSON, in file: String, documents: [String: LogicJSON]) throws -> LogicJSON {
    if let reference = value["$ref"]?.text {
      let parts = reference.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
      let name = parts[0].isEmpty ? file : URL(fileURLWithPath: String(parts[0])).lastPathComponent
      var target = documents[name]
      if parts.count == 2 {
        for key in parts[1].split(separator: "/") { target = target?[String(key)] }
      }
      guard let target else { throw LogicError.invalidRuleTable }
      return try inline(target, in: name, documents: documents)
    }
    if let object = value.object {
      return .object(try object.filter { !["$schema", "$id", "description"].contains($0.key) }
        .mapValues { try inline($0, in: file, documents: documents) })
    }
    if let array = value.array { return .array(try array.map { try inline($0, in: file, documents: documents) }) }
    return value
  }

  func prompt(_ feature: RentalFeature, values: [String: String] = [:], suffix: String = "", cloud: Bool = false) -> String {
    let template = feature == .picture && !cloud ? devicePicturePrompt : prompts[feature]!
    let slots = try! NSRegularExpression(pattern: #"(?<!\{)\{([a-z_]+)\}(?!\})"#)
    let range = NSRange(template.startIndex..., in: template)
    let filled = NSMutableString(string: template)
    for match in slots.matches(in: template, range: range).reversed() {
      let key = (template as NSString).substring(with: match.range(at: 1))
      if let value = values[key] { filled.replaceCharacters(in: match.range, with: value) }
    }
    let text = (filled as String) + suffix
    return cloud ? text + "\n\n" + schemaText[feature]! : text
  }

  /// Text fallback reads get a JSON example. Guided reads get their answer shape from the generation guide.
  func instructions(_ feature: RentalFeature, guided: Bool = false) -> String {
    let fields = "Fill only the answer fields. Copy words from the text exactly. Do not work anything out."  // words-ok: model instruction, never on screen
    guard let example = feature.deviceAnswerExample, !guided || feature == .picture else { return fields }
    let format = guided ? "" : "Return JSON only. " // words-ok: model instruction, never on screen
    return fields + "\n\n" + format + "Example answer: " + example // words-ok: model instruction, never on screen
  }
}

struct RentalAnswer {
  let value: LogicJSON
  let side: Side
  let chip: SourceChip.Side?
  let notices: [String]
  let blankLabel: Bool

  init<T>(value: LogicJSON, answer: Answer<T>, notices: [String] = [], blankLabel: Bool = false) {
    self.value = value
    self.notices = notices
    self.blankLabel = blankLabel
    chip = AppModel.side(answer.source, reported: answer.sourceReported)
    side = answer.sourceReported ? (answer.source == .onDevice ? .device : .cloud) : .typed
  }
}

extension AppModel {
  func readingStatus(sendId: String?) -> String {
    sendId.flatMap { cloudCredentialWaits[$0] } ?? S.t("common.reading")
  }

  var markTextLimit: Int { rentalAI.markTextLimit }
  var renterValues: [String] { rentals.flatMap { [$0.renterName, $0.renterContact].compactMap { $0 } } }
  var rentalOwner: String { defaults.string(forKey: Self.ownerKey) ?? "" }

  func featureSpec(_ feature: RentalFeature, mode override: InferenceMode? = nil, models: [String] = []) -> FeatureSpec {
    let mode = override ?? feature.mode
    let allowed: Set<InferenceMode> = switch feature {
    case .picture: [.preferOnDevice, .onlyOnDevice, .onlyInCloud]
    case .noteMarks, .comparePart: [.preferOnDevice, .onlyOnDevice]
    case .compareKit: [.onlyInCloud]
    case .packet: [.preferInCloud, .onlyOnDevice, .onlyInCloud]
    }
    return FeatureSpec(id: feature.rawValue, mode: mode, allowedModes: allowed, cloudModels: models,
                       instructions: mode == .onlyOnDevice ? rentalAI.instructions(feature) : nil,
                       cloudTimeout: feature == .packet ? .seconds(120) : .seconds(45),
                       deviceAnswerTokens: 256, deviceAfterCloud: false,
                       deviceSalvage: feature.deviceRepairList != nil)
  }

  /// A model answer as JSON: trimmed, a code fence taken off, and a bare array put under `arrayKey` when the schema has
  /// one list. The guided calls never need this; it keeps an odd answer (an older OS, a cloud reply) readable.
  nonisolated static func answerJSON(_ text: String, arrayKey: String? = nil) -> LogicJSON? {
    var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if t.hasPrefix("```") {
      t = String(t.drop { $0 != "\n" }.dropFirst())
      if t.hasSuffix("```") { t = String(t.dropLast(3)) }
      t = t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    guard let json = try? LogicJSON(json: t) else { return nil }
    if let arrayKey, json.array != nil { return .object([arrayKey: json]) }
    return json
  }

  /// A device read as a guided value: the model fills `T`, then the same checks run on its JSON.
  func readOnDevice<T: Generable>(_ feature: FeatureSpec, text: String, generating type: T.Type, arrayKey: String? = nil,
                                  check: @escaping @Sendable (LogicJSON) -> LogicJSON?) async -> RentalAnswer? {
    let owner = rentalOwner
    let shop = workspace?.createdAt
    guard await deviceReadReady(), owner == rentalOwner, shop == workspace?.createdAt else { return nil }
    let json: @Sendable (T) -> LogicJSON? = { Self.answerJSON($0.generatedContent.jsonString, arrayKey: arrayKey) }
    let outcome = await ai.router.run(feature.onlyOnDevice, prompt: text, generating: type) { value in
      if let value = json(value), check(value) != nil { return .pass }
      return .reject(reason: "schema", rule: "Use the requested fields and copy evidence exactly.")  // words-ok: model instruction or log reason, never on screen
    }
    gateState = ai.gate.state
    await refreshLedger()
    guard !Task.isCancelled, owner == rentalOwner, shop == workspace?.createdAt, let answer = outcome.answer,
          let value = json(answer.value).flatMap(check) else { return nil }
    return RentalAnswer(value: value, answer: answer)
  }

  func deviceReadReady() async -> Bool {
    if gateState != .ready { await refreshGate() }
    return gateState == .ready && !Task.isCancelled
  }

  private func rentalCloudModel(_ feature: RentalFeature, text: String) -> String? {
    guard flags.isCloudOn, cloudBlock(text: text, personalFields: renterValues) == nil else { return nil }
    return config.modelList(feature.modelKey).first
  }

  func rentalSend(_ feature: RentalFeature, text: String, files: [FilePart] = [],
                  partPreviews: [SendRequest.PartPreview] = []) -> SendRequest? {
    guard let model = rentalCloudModel(feature, text: text) else { return nil }
    return SendRequest(feature: feature.rawValue, title: featureWords(feature.rawValue), modelName: model,
                       text: text, files: files, partPreviews: partPreviews,
                       owner: rentalOwner, shop: workspace?.createdAt)
  }

  func loggedSend(_ request: SendRequest) -> Bool {
    guard request.owner == rentalOwner, request.shop == workspace?.createdAt else { return false }
    return confirm(feature: request.feature, id: request.id.uuidString.lowercased(), text: request.text,
                   files: request.files)
  }

  func confirm(feature: String, id: String, text: String, files: [FilePart] = []) -> Bool {
    guard let record = payloads.first(where: { $0.attemptId == id && $0.feature == feature }),
          record.contentBytes == text.utf8.count + files.reduce(0, { $0 + $1.data.count }) else { return false }
    return record.payloadSha256 == Self.sendFingerprint(text: text, files: files)
  }

  /// The router's device retry adds a rule to its prompt. Cloud retries send the same approved text.
  func readInCloud(_ spec: FeatureSpec, text: String, files: [FilePart] = [],
                   sendId: String, check: (LogicJSON) -> LogicJSON?) async throws -> RentalAnswer {
    let owner = rentalOwner
    let shop = workspace?.createdAt
    for _ in 0..<2 {
      guard !Task.isCancelled, confirm(feature: spec.id, id: sendId, text: text, files: files),
            flags.isCloudOn, owner == rentalOwner, shop == workspace?.createdAt,
            cloudBlock(text: text, personalFields: renterValues) == nil else { throw HybridError(.cloudOff) }
      // Multiple sends can share a feature, so each task carries its own status update.
      let result = await AIService.$credentialWait.withValue({
        guard !Task.isCancelled, owner == self.rentalOwner, shop == self.workspace?.createdAt else { return }
        self.cloudCredentialWaits[sendId] = self.linker?.currentUID == nil
          ? S.t("wait.sign_in") : S.t("wait.cloud_pending")
      }) {
        await ai.router.run(spec, prompt: text, files: files)
      }
      cloudCredentialWaits.removeValue(forKey: sendId)
      guard !Task.isCancelled, owner == rentalOwner, shop == workspace?.createdAt else { throw HybridError(.cloudOff) }
      switch result {
      case let .answer(answer):
        if let value = Self.answerJSON(answer.value).flatMap(check) {
          await refreshLedger()
          return RentalAnswer(value: value, answer: answer)
        }
        await ai.ledger.record(LedgerEntry(feature: spec.id, source: answer.source, ok: false, rejectReason: "schema",
                                           failure: .badOutput, modelName: answer.modelName,
                                           milliseconds: answer.milliseconds, at: .now))
      case let .failed(kind, detail):
        await refreshLedger()
        throw HybridError(kind, detail)
      }
    }
    await refreshLedger()
    throw HybridError(.badOutput)
  }

  private func cloudPictureText(_ label: String) -> String {
    let fields = (try? LogicJSON.object(["part_label": .string(label)]).jsonText()) ?? ""
    return rentalAI.prompt(.picture, suffix: "\n\n" + fields, cloud: true)
  }

  func pictureReadUnavailable(label: String) -> Bool {
    gateState != .ready && (!online || rentalCloudModel(.picture, text: cloudPictureText(label)) == nil)
  }

  func pictureRequest(_ photo: FilePart, label: String) -> SendRequest? {
    guard Evidence(photo) != nil else { return nil }
    var photo = photo
    photo.label = label
    return rentalSend(.picture, text: cloudPictureText(label), files: [photo])
  }

  func readPicture(_ photo: FilePart, label: String) async -> (answer: RentalAnswer?, attempted: Bool) {
    let owner = rentalOwner
    let shop = workspace?.createdAt
    guard Evidence(photo) != nil, !personalHit(label, denyList: renterValues),
          await deviceReadReady(), owner == rentalOwner, shop == workspace?.createdAt else { return (nil, false) }
    // The local model takes text. Vision reads the label and recognizes image subjects on the phone.
    let hints = await Task.detached(operation: { Self.pictureHints(photo.data) }).value
    guard !Task.isCancelled, owner == rentalOwner, shop == workspace?.createdAt else { return (nil, false) }
    guard let hints else { return (nil, true) }
    let answer = await readPictureHints(hints)
    return (answer, gateState == .ready)
  }

  func readPictureHints(_ hints: String) async -> RentalAnswer? {
    guard var observations = (try? LogicJSON(json: hints))?.object else { return nil }
    let observed = observations["label_text"]?.text ?? ""
    let subjects = (observations["subjects"]?.array ?? []).compactMap(\.text)
      .filter { !Self.isBroadPictureLabel($0) }.prefix(4)
    guard !observed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !subjects.isEmpty else { return nil }
    observations["subjects"] = .array(subjects.map(LogicJSON.string))
    guard let hints = try? LogicJSON.object(observations).jsonText() else { return nil }

    let instruction = "\n\nUse only these observations from the picture: "  // words-ok: model instruction or log reason, never on screen
    let checks = rentalAI.checks
    let text = rentalAI.prompt(.picture) + instruction + hints
    return await readCheckedOnDevice(featureSpec(.picture, mode: .onlyOnDevice), text: text,
                                     generating: PictureAnswer.self) { raw, _ in
      let fields: LogicJSON = .object([
        "object": .string(raw["object"]?.text ?? ""),
        "label_text": .string(raw["label_text"]?.text ?? ""),
        "marks": .array(raw["marks"]?.array ?? []),
      ])
      guard let proposal = checks.checkF1(fields)?["proposal"], let object = proposal["object"]?.text,
            let label = proposal["label_text"]?.text else { return nil }
      let description = plainAnswer(object)
      let objectText = Self.isBroadPictureLabel(description) ? "" : description
      let labelText = plainAnswer(label)
      guard labelText.isEmpty || observed.range(of: labelText, options: .literal) != nil else { return nil }
      let hasText = [objectText, labelText].contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
      return .object(["proposal": hasText ? .object([
        "object": .string(objectText), "label_text": .string(labelText), "marks": .array([]),
      ]) : .null])
    }
  }

  func readPictureInCloud(_ request: SendRequest) async -> RentalAnswer? {
    guard request.feature == RentalFeature.picture.rawValue, request.files.count == 1,
          loggedSend(request), let file = request.files.first, let label = file.label,
          request.text == cloudPictureText(label),
          (try? ReturnWitnessLogic.cloudBody(.f1, .object([
            "part_label": .string(label), "image": .string(file.data.base64EncodedString()), "consent": .bool(true),
          ]))) != nil else { return nil }
    let spec = featureSpec(.picture, mode: .onlyInCloud, models: config.modelList(ModelLists.lightKey))
    return try? await readInCloud(spec, text: request.text, files: request.files,
                                  sendId: request.id.uuidString.lowercased(),
                                  check: { Self.checkedPicture($0, checks: self.rentalAI.checks) })
  }

  nonisolated private static func checkedPicture(_ answer: LogicJSON, checks: AIChecks) -> LogicJSON? {
    guard let value = checks.checkF1(answer), let proposal = value["proposal"] else { return nil }
    let fields = [proposal["object"], proposal["label_text"]] + (proposal["marks"]?.array ?? []).map { $0["text"] }
    return fields.contains { $0?.text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false } ? value : nil
  }

  nonisolated private static func pictureHints(_ data: Data) -> String? {
    let text = VNRecognizeTextRequest()
    let objects = VNClassifyImageRequest()
    do { try VNImageRequestHandler(data: data).perform([text, objects]) } catch { return nil }
    let labels = (text.results ?? []).prefix(6).compactMap { $0.topCandidates(1).first?.string }
    let subjects = (objects.results ?? []).filter { $0.confidence >= 0.15 }.map(\.identifier)
    guard !labels.isEmpty || !subjects.isEmpty else { return nil }
    return try? LogicJSON.object([
      "label_text": .string(labels.joined(separator: " ")),
      "subjects": .array(subjects.map(LogicJSON.string)),
    ]).jsonText()
  }

  nonisolated private static func isBroadPictureLabel(_ label: String) -> Bool {
    let broad: Set<String> = [
      "adult", "person", "people", "child", "man", "woman", "hand", "finger",
      "material", "texture", "structure", "object", "thing", "indoor", "outdoor",
      "a", "an", "the", "part",
    ]
    let words = label.lowercased().split { !$0.isLetter && !$0.isNumber }
    return words.allSatisfy { broad.contains(String($0)) }
  }

  func readNoteMarks(_ note: String, labels: [String], onScreenLabel: String? = nil) async -> RentalAnswer? {
    let values = renterValues
    guard !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
          !([note] + labels).contains(where: { personalHit($0, denyList: values) }),
          let labelsJSON = try? LogicJSON.array(labels.map(LogicJSON.string)).jsonText() else { return nil }
    let text = rentalAI.prompt(.noteMarks, values: ["note": note, "part_labels": labelsJSON])
    let checks = rentalAI.checks
    return await readCheckedOnDevice(featureSpec(.noteMarks, mode: .onlyOnDevice), text: text,
                                     generating: NoteMarksAnswer.self, ignoreOmitted: { quote in
      checks.isNoDamageNoteQuote(note, quote: quote)
    }) { raw, requireGrounded in
      let input = LogicJSON.object(["marks": .array(raw["marks"]?.array ?? [])])
      return checks.checkF2(input, note: note, labels: labels, device: true, requireGroundedMark: requireGrounded,
                            onScreenLabel: onScreenLabel)
    }
  }

  func comparePartNotes(out: String, back: String) async -> RentalAnswer? {
    let values = renterValues
    guard !back.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
          ![out, back].contains(where: { personalHit($0, denyList: values) }) else { return nil }
    let text = rentalAI.prompt(.comparePart, values: ["out": out, "back": back])
    let checks = rentalAI.checks
    let markLimit = markTextLimit
    return await readCheckedOnDevice(featureSpec(.comparePart, mode: .onlyOnDevice), text: text,
                                     generating: ComparePartAnswer.self) { raw, requireGrounded in
      let same = raw["same"] == .null ? nil : raw["same"]
      let input = LogicJSON.object([
        "same": same ?? .bool(false),
        "changes": .array(raw["changes"]?.array ?? []),
      ])
      guard var checked = checks.checkF3(input, back: back, out: out, device: true,
                                         requireGroundedChange: requireGrounded)?.object else { return nil }
      checked["changes"] = .array((checked["changes"]?.array ?? []).filter {
        ($0["quote"]?.text?.unicodeScalars.count ?? 0) <= markLimit
      })
      if same == nil || raw["changes"] == .null { checked["same"] = .null }
      return .object(checked)
    }
  }
}

extension LogicJSON {
  nonisolated func jsonText() throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return String(decoding: try encoder.encode(self), as: UTF8.self)
  }
}

extension FeatureSpec {
  var onlyOnDevice: Self {
    var local = self
    local.mode = .onlyOnDevice
    // A missing source on a rejected reply can make the router pin its retry to cloud.
    local.cloudModels = []
    return local
  }
}
