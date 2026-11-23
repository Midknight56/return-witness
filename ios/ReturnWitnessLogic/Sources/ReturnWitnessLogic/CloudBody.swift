public struct PartNotes: Codable, Equatable, Sendable {
  public var partId: String
  public var out: [String]
  public var back: [String]

  public init(partId: String, out: [String], back: [String]) {
    self.partId = partId
    self.out = out
    self.back = back
  }

  enum CodingKeys: String, CodingKey {
    case out, back
    case partId = "part_id"
  }
}

public enum CloudFeature: Sendable { case f1, f4, f5 }

public func cloudBody(_ feature: CloudFeature, _ input: LogicJSON) throws -> LogicJSON {
  switch feature {
  case .f1:
    guard input["consent"] == .bool(true) else { throw LogicError.pictureConsent }
    return .object([
      "part_label": .string(try cloudText(input["part_label"])),
      "image": .string(try cloudText(input["image"])),
    ])
  case .f4:
    let parts = try cloudArray(input["parts"]).map { part in
      LogicJSON.object([
        "part_id": .string(try cloudText(part["part_id"])),
        "out": .array(try cloudArray(part["out"]).map { .string(try cloudText($0)) }),
        "back": .array(try cloudArray(part["back"]).map { .string(try cloudText($0)) }),
      ])
    }
    return .object(["parts": .array(parts)])
  case .f5:
    return try LogicJSON(encoding: PacketFacts(input))
  }
}

struct PacketFacts: Encodable {
  struct Missing: Encodable {
    let label: String
    let missing: Int
  }

  struct Mark: Encodable {
    let text: String
    let status: String
  }

  let counts: Counts
  let missing: [Missing]
  let marks: [Mark]

  init(_ input: LogicJSON) throws {
    let counts = input["counts"]
    self.counts = try Counts(
      expected: cloudCount(counts?["expected"]),
      out: cloudCount(counts?["out"]),
      back: cloudCount(counts?["back"])
    )
    missing = try cloudArray(input["missing"]).map { item in
      try Missing(label: cloudText(item["label"]), missing: cloudCount(item["missing"]))
    }
    marks = try cloudArray(input["marks"]).map { mark in
      try Mark(text: cloudText(mark["text"]), status: cloudText(mark["status"]))
    }
  }
}

private func cloudText(_ value: LogicJSON?) throws -> String {
  guard let text = value?.text else { throw LogicError.invalidCloudBody }
  return text
}

private func cloudArray(_ value: LogicJSON?) throws -> [LogicJSON] {
  guard let array = value?.array else { throw LogicError.invalidCloudBody }
  return array
}

private func cloudCount(_ value: LogicJSON?) throws -> Int {
  guard let count = value?.integer, (0...9_007_199_254_740_991).contains(count) else {
    throw LogicError.invalidCloudBody
  }
  return count
}
