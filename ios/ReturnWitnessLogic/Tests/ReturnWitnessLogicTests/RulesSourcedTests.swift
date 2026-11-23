import Foundation
import ReturnWitnessLogic
import Testing

struct RulesSourcedTests {
  @Test func eachReturnLimitMatchesItsCitedSchema() throws {
    let rows = try #require(try Fixtures.json("rules/return_rules.json").object)
    let rules = try ReturnRules(shared: Fixtures.shared)
    #expect(Set(ReturnRules.Limit.allCases.map(\.rawValue)) == Set(rows.keys))
    let citation = try NSRegularExpression(pattern: #"^(\S+) (\S+): "([^"]+)": (\d+)$"#)
    for (name, row) in rows {
      let source = try #require(row["source"]?.text)
      let text = source as NSString
      let match = try #require(citation.firstMatch(in: source, range: NSRange(location: 0, length: text.length)))
      let segments = (1..<match.numberOfRanges).map { text.substring(with: match.range(at: $0)) }
      let path = segments[1].replacingOccurrences(of: "[", with: ".").replacingOccurrences(of: "]", with: "")
      var node: LogicJSON? = try Fixtures.json("schemas/\(segments[0])")
      for key in path.split(separator: ".").map(String.init) {
        if let index = Int(key) { node = node?.array?[index] } else { node = node?[key] }
      }
      let limit = try #require(ReturnRules.Limit(rawValue: name))
      #expect(rules[limit] == node?[segments[2]]?.integer)
      #expect(rules[limit] == Int(segments[3]))
      #expect(rules[limit] == row["value"]?.integer)
    }
  }
}
