import Foundation
import ReturnWitnessLogic
import Testing

enum Fixtures {
  static let shared: URL = {
    var folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    while folder.path != "/" {
      let shared = folder.appending(path: "shared", directoryHint: .isDirectory)
      if FileManager.default.fileExists(atPath: shared.appending(path: "logic").path) {
        return shared
      }
      folder.deleteLastPathComponent()
    }
    preconditionFailure("Could not locate the shared folder")
  }()

  static func load<T: Decodable>(_ path: String, as type: T.Type = T.self) throws -> T {
    try JSONDecoder().decode(type, from: Data(contentsOf: shared.appending(path: path)))
  }

  static func json(_ path: String) throws -> LogicJSON { try load(path) }

  static func fixture(_ path: String) throws -> LogicJSON { try json("fixtures/\(path).json") }

  static func cases(_ path: String) throws -> [LogicJSON] {
    let cases = try #require(try fixture(path)["cases"]?.array)
    try #require(!cases.isEmpty)
    return cases
  }

  static func record<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
    try #require(try fixture("logic/domain_records")[name]).decode(type)
  }

  static func equal<T: Encodable>(_ actual: T, _ expected: LogicJSON?) throws {
    #expect(try LogicJSON(encoding: actual) == expected)
  }

  static func words() throws -> [String: String] { try load("tables/strings.domain.en.json") }
}
