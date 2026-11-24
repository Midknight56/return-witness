import Observation
import SwiftUI

@MainActor @Observable
final class Nav {
  enum Sheet: String, Identifiable {
    case gate, preview, ledger, privacy, about, status, account, saveCopy, restore, older
    var id: String { rawValue }
  }

  enum RentalRoute: Hashable {
    case desk, kits, kit(String?), out(String), back(String), pair(String), missing(String), marks(String), sign(String), packet(String), history
  }

  var rental: RentalRoute = .desk
  var tab: MainTab = .home
  var sheet: Sheet?

  func close() { sheet = nil }
}
