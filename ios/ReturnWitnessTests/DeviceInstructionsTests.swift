import Foundation
import HybridKit
import Testing
@testable import ReturnWitness

/// A device prompt that carries the raw answer schema can make a small on device model echo the schema back (Pixel
/// probe, 25 Nov). The device gets an example for text reads and a guide for packets. The cloud keeps its schema.
@MainActor
struct DeviceInstructionsTests {
  @Test func deviceInstructionsCarryNoSchemaText() {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    for feature in RentalFeature.allCases where feature != .compareKit {
      let text = app.featureSpec(feature, mode: .onlyOnDevice).instructions ?? ""
      for mark in ["\"properties\"", "\"required\"", "\"type\"", "\"additionalProperties\""] {
        #expect(!text.contains(mark), "\(feature) device instructions hold schema text \(mark)")
      }
      #expect(!text.isEmpty, "\(feature) has device instructions")
    }
  }

  @Test func comparePromptListsEachKindSeparately() {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let prompt = rig.app.rentalAI.prompt(.comparePart, values: ["out": "Clean", "back": "New dent"])
    #expect(prompt.contains(#""scratch", "dent", "crack", "missing_piece", "dirt", "other""#))
    #expect(!prompt.contains("dirt or other"))
  }

  @Test func cloudPromptsKeepTheSchema() {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    #expect(app.featureSpec(.packet).instructions == nil)
    #expect(app.rentalAI.prompt(.packet, cloud: true).contains("\"properties\""))
    #expect(!app.rentalAI.prompt(.packet).contains("\"properties\""))
  }
}

extension DeviceInstructionsTests {
  @Test func devicePictureShowsOneNeutralExampleMark() {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let example = #"Example answer: {"object":"black camera body","label_text":"EOS 90D","marks":[{"text":"none","kind":"other"}]}"#
    #expect(rig.app.featureSpec(.picture, mode: .onlyOnDevice).instructions?.contains(example) == true)
  }
}
