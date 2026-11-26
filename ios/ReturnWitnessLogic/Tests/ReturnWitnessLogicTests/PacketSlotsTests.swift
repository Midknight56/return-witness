import ReturnWitnessLogic
import Testing

struct PacketSlotsTests {
  let checks = try! AIChecks(shared: Fixtures.shared)
  let words = try! Fixtures.words()

  @Test func sharedPacketDrafts() throws {
    let packet = try Fixtures.fixture("ai/f5_facts")
    let facts = try #require(packet["facts"])
    let slots = try #require(packet["slots"]).decode([String: String].self)
    for (index, item) in try Fixtures.cases("ai/f5_facts").enumerated() {
      let result = try checks.checkF5(#require(item["answer"]), facts: facts, slots: slots, words: words)
      #expect(result.source.rawValue == item["source"]?.text, "Case \(index + 1)")
      #expect(result.reason?.rawValue == item["reason"]?.text, "Case \(index + 1)")
      if let body = item["body"]?.text { #expect(result.body == body, "Case \(index + 1)") }
    }
  }

  @Test func sharedPacketMarkDrafts() throws {
    let packet = try Fixtures.fixture("ai/f5_facts")
    for group in try #require(packet["markCases"]?.array) {
      let facts = try #require(group["facts"])
      let slots = try #require(group["slots"]).decode([String: String].self)
      for item in try #require(group["cases"]?.array) {
        let name = try #require(item["name"]?.text)
        let result = try checks.checkF5(#require(item["answer"]), facts: facts, slots: slots, words: words)
        #expect(result.source.rawValue == item["source"]?.text, "\(name)")
        #expect(result.reason?.rawValue == item["reason"]?.text, "\(name)")
      }
    }
  }

  @Test func repeatedSlotsAndLocalFallback() throws {
    let packet = try Fixtures.fixture("ai/f5_facts")
    let facts = try #require(packet["facts"])
    let slots = try #require(packet["slots"]).decode([String: String].self)
    let answer = LogicJSON.object(["body": .string("{{SHOP}} on {{DATE}}. Checked at {{SHOP}}. Back: 11.")])
    let filled = try checks.checkF5(answer, facts: facts, slots: slots, words: words)
    #expect(filled.source == .model)
    #expect(filled.body == "\(slots["SHOP"]!) on \(slots["DATE"]!). Checked at \(slots["SHOP"]!). Back: 11.")
    let missing = try checks.checkF5(answer, facts: facts, slots: ["SHOP": slots["SHOP"]!], words: words)
    #expect(missing.source == .builtin)
    #expect(missing.reason == .slots)
    #expect(missing.body.contains(words["packet.date_fallback"]!))
    let stray = LogicJSON.object(["body": .string("{{SHOP}} on {{DATE}}. Back: 13.")])
    let rejected = try checks.checkF5(stray, facts: facts, slots: slots, words: words)
    #expect(rejected.reason == .number)
    #expect(rejected.body.contains("11"))
    #expect(!rejected.body.contains("13"))
    let extra = LogicJSON.object(["body": .string("{{SHOP}} on {{DATE}}. {{EXTRA}}")])
    let fallback = try checks.checkF5(extra, facts: facts, slots: slots, words: words)
    #expect(fallback.reason == .slots)
    #expect(fallback.body.contains(slots["SHOP"]!))
    #expect(fallback.body.contains(slots["DATE"]!))
    #expect(!fallback.body.contains("{{"))
  }
}
