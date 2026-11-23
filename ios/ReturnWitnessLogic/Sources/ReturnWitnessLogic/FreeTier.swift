import Foundation

/// Reference limits from the shared logic, read on 17 November 2026.
public struct FreeTier: Sendable {
  public let dailyRequests: [String: Int]
  public let heavyList: [String]
  public let lightList: [String]

  public var heavyDailyRequests: Int {
    heavyList.reduce(0) { $0 + dailyRequests[$1, default: 0] }
  }

  public var heavyOnlyDailyRequests: Int {
    heavyList.filter { !lightList.contains($0) }.reduce(0) { $0 + dailyRequests[$1, default: 0] }
  }

  public init(shared: URL) throws {
    let models = try JSONDecoder().decode([String].self, from: Data(contentsOf: shared.appending(path: "tables/model-allowlist.json")))
    // Machine identifiers from the model table.
    let lite = "gemini-3.5-flash-lite"
    let heavy = "gemini-4-hydrogen"
    let flash = "gemini-3.8-flash"
    let reference = [lite: 500, heavy: 20, flash: 20]
    guard models.count == reference.count, Set(models) == Set(reference.keys) else {
      throw LogicError.invalidModelTable
    }
    dailyRequests = reference
    heavyList = [lite, heavy, flash]
    lightList = [lite, flash]
  }
}
