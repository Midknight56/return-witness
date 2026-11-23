import ReturnWitnessLogic
import Testing

struct BytesTests {
  @Test func decimalByteFormatting() throws {
    let words: [String: String] = try Fixtures.load("tables/strings.en.json")
    for item in try Fixtures.cases("logic/bytes_text") {
      let input = try #require(item["input"]?.integer)
      let expected = try #require(item["expect"]?.text)
      #expect(bytesText(input, bytes: { words["common.bytes"]!.replacingOccurrences(of: "{n}", with: String($0)) }) == expected)
    }
  }
}
