import Foundation
import ReturnWitnessLogic
import Testing

struct PacketSlotsTests {
  let checks = try! AIChecks(shared: Fixtures.shared)
  let words = try! Fixtures.words()

  @Test func sharedPacketDraftsUseTheBuiltSummary() throws {
    let packet = try Fixtures.fixture("ai/f5_facts")
    let groups = [packet] + (packet["returnCases"]?.array ?? []) + (packet["markCases"]?.array ?? [])
    for group in groups {
      let facts = try #require(group["facts"])
      let slots = try #require(group["slots"]).decode([String: String].self)
      let basic = try checks.checkF5(.null, facts: facts, slots: slots, words: words)
      for item in try #require(group["cases"]?.array) {
        let answer = try #require(item["answer"])
        let result = try checks.checkF5(answer, facts: facts, slots: slots, words: words)
        #expect(result.source == .builtin, "Case: \(item["name"]?.text ?? "")")
        #expect(result.body == basic.body)
        #expect(result.reason == (item["reason"]?.text == "schema" ? .schema : .wording))
      }
    }
  }

  @Test func theBuiltSummaryKeepsSafeSlotsAndLocalFallbacks() throws {
    let packet = try Fixtures.fixture("ai/f5_facts")
    let facts = try #require(packet["facts"])
    let slots = try #require(packet["slots"]).decode([String: String].self)
    let answer = LogicJSON.object(["body": .string("Thank you for renting with us.")])
    let filled = try checks.checkF5(answer, facts: facts, slots: slots, words: words)
    #expect(filled.body.hasPrefix("Return summary for \(slots["SHOP"]!) on \(slots["DATE"]!).\n"))
    let missing = try checks.checkF5(answer, facts: facts, slots: ["SHOP": "{{DATE}}"], words: words)
    #expect(missing.source == .model)
    #expect(missing.body.contains(words["packet.shop_fallback"]!))
    #expect(missing.body.contains(words["packet.date_fallback"]!))
    #expect(!missing.body.contains("{{"))
  }
}

extension PacketSlotsTests {
  @Test(arguments: [
    "Thank you for renting with us.",
    "  Thank you for renting with us.\n",
    "Thank you for renting with us from your return kit today today.",
  ])
  func closingFollowsTheBuiltSummary(_ body: String) throws {
    let packet = try Fixtures.fixture("ai/recorded_device_answers")
    let facts = try #require(packet["facts"])
    let slots = try #require(packet["slots"]).decode([String: String].self)
    let result = try checks.checkF5(.object(["body": .string(body)]), facts: facts, slots: slots, words: words)
    let basic = try checks.checkF5(.null, facts: facts, slots: slots, words: words).body
    #expect(result.source == .model)
    #expect(result.reason == nil)
    #expect(result.body == basic + "\n" + body.trimmingCharacters(in: .whitespacesAndNewlines))
  }

  @Test(arguments: [
    "thank you for renting with us.",
    "Thank you for renting with us!",
    "Thank you for renting  with us.",
    "**Thank you for renting with us.**",
    "Thank you for renting with us. Thank you.",
    "Thank you for renting Acme.",
    "Thank you for renting 8 kits.",
    "Thank you for renting with us from your return kit today today today.",
    "Thank you for renting with {{SHOP}}.",
  ])
  func closingOutsideTheSharedRuleUsesTheBuiltSummary(_ body: String) throws {
    let packet = try Fixtures.fixture("ai/recorded_device_answers")
    let facts = try #require(packet["facts"])
    let slots = try #require(packet["slots"]).decode([String: String].self)
    let result = try checks.checkF5(.object(["body": .string(body)]), facts: facts, slots: slots, words: words)
    let basic = try checks.checkF5(.null, facts: facts, slots: slots, words: words).body
    #expect(result.source == .builtin)
    #expect(result.reason == .wording)
    #expect(result.body == basic)
  }
}
