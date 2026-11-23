import Foundation
import ReturnWitnessLogic
import Testing

struct FreeTierTests {
  @Test func orderedListsAndModelTable() throws {
    let config = try Fixtures.json("../firebase/remoteconfig.template.json")
    let models = try Fixtures.load("tables/model-allowlist.json", as: [String].self)
    let tier = try FreeTier(shared: Fixtures.shared)
    let parameters = try #require(config["parameters"])
    let heavy = try #require(parameters["cloud_models_heavy"]?["defaultValue"]?["value"]?.text)
    let light = try #require(parameters["cloud_models_light"]?["defaultValue"]?["value"]?.text)
    let matches = tier.heavyList == heavy.components(separatedBy: ",")
      && tier.lightList == light.components(separatedBy: ",")
      && Set(tier.dailyRequests.keys) == Set(models)
    #expect(matches)
  }

  @Test func sharedCapacityIsCountedOnce() throws {
    let tier = try FreeTier(shared: Fixtures.shared)
    #expect(tier.heavyDailyRequests == 540)
    #expect(tier.heavyOnlyDailyRequests == 20)
  }
}
