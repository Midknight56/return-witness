import Foundation
import ReturnWitnessLogic
import Testing
@testable import ReturnWitness

@MainActor
struct DeskAndKitTests {
  @Test func setupSavesTheShopAndOnlyOneStarter() throws {
    let rig = Rig(workspace: false)
    defer { rig.fixture.cleanUp() }
    let starter = try #require(rig.app.starterKits.last)
    #expect(rig.app.startShop(name: "Studio", starter: starter))
    #expect(rig.app.workspace?.name == "Studio")
    #expect(rig.app.settings?.shopName == "Studio")
    #expect(rig.app.currentKits.map(\.parts) == [starter.parts])
    #expect(!rig.app.startShop(name: "Another", starter: starter))
    #expect(rig.app.currentKits.count == 1)
  }

  @Test func anOpenRentalStaysOnItsOriginalKitVersion() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let (kit, id) = try rentalSample(rig.app)
    let next = try #require(rig.app.saveKit(name: "New plate", parts: kit.parts, editing: kit.id))
    #expect(next.version == 2)
    #expect(rig.app.currentKits.map(\.id) == [next.id])
    #expect(rig.app.rentalView(id)?.kit == kit)
    #expect(rig.app.saveKit(name: "Blank", parts: [], editing: nil) == nil)
  }
}

@MainActor
func rentalSample(_ app: AppModel) throws -> (Kit, String) {
  let part = Part(partId: UUID().uuidString.lowercased(), label: "Plate", qty: 2, assetTag: "Desk A", views: [.front])
  let kit = try #require(app.saveKit(name: "Plate kit", parts: [part], editing: nil))
  let id = try #require(app.openRental(kit.id, due: .now))
  return (kit, id)
}
