import Observation
import ReturnWitnessLogic
import SwiftUI

@MainActor @Observable
final class Nav {
  enum Sheet: String, Identifiable {
    case gate, preview, ledger, privacy, about, status, account, saveCopy, restore, older
    var id: String { rawValue }
  }

  enum RentalRoute: Hashable {
    case desk, kits, kit(String?), out(String), back(String), pair(String), missing(String), marks(String), sign(String), packet(String), history
    case typeBack(String, part: String?, angle: ReturnWitnessLogic.View?)
  }

  var rental: RentalRoute = .desk
  var tab: MainTab = .home
  var sheet: Sheet?

  func close() { sheet = nil }
}

extension Nav.RentalRoute {
  /// A form, review or sign step: the tab bar hides and the next step is pinned at the bottom.
  var isTask: Bool {
    switch self {
    case .desk, .kits, .history: false
    case .kit, .out, .back, .typeBack, .pair, .missing, .marks, .sign, .packet: true
    }
  }
}
