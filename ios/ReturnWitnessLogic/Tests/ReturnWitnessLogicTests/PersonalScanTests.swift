import ReturnWitnessLogic
import Testing

struct PersonalScanTests {
  @Test func literalValuesOnlyFromTheCurrentCall() {
    #expect(personalReason("Reference A.14", denyList: [" a.14 "]) == .value)
    #expect(!personalHit("Reference AB14", denyList: ["A.14", " "]))
    #expect(!personalHit("Reference A.14", denyList: []))
  }

  @Test func sharedValuesEmailAndPhoneExamples() throws {
    let cases = try Fixtures.cases("logic/personal_scan")
    let labels = ["literal value", "email", "phone", "value before email, phone and code",
                  "email before phone and code", "phone before code", "phone uses shared space rules",
                  "literal trimming uses shared space rules"]
    let relevant = cases.filter { labels.contains($0["label"]?.text ?? "") }
    #expect(relevant.count == labels.count)
    for item in relevant {
      let text = try #require(item["text"]?.text)
      let values = try #require(item["values"]).decode([String].self)
      #expect(personalReason(text, denyList: values)?.rawValue == item["reason"]?.text)
      #expect(personalHit(text, denyList: values))
    }
  }
}
