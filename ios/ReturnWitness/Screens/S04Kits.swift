import SwiftUI

struct KitsScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav

  var body: some View {
    ScreenFrame(title: S.t("kits.title"), titleID: "kits.title",
                lead: HeaderLead(key: "common.back", id: "kits.back") { nav.rental = .desk }) {
      RentalButton(key: "kits.new", main: true) { nav.rental = .kit(nil) }
      if app.currentKits.isEmpty { Text(S.t("kits.empty")).font(T.body).foregroundStyle(T.p.text) }
      if !app.currentKits.isEmpty {
        ListCard {
          ForEach(app.currentKits, id: \.id) { kit in
            ListRow(name: kit.name) { nav.rental = .kit(kit.id) }
          }
        }
      }
    }
  }
}
