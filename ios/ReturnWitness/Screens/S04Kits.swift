import SwiftUI

struct KitsScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav

  var body: some View {
    ScreenFrame(title: S.t("kits.title"), titleID: "kits.title") {
      HStack(spacing: T.gap) {
        RentalButton(key: "common.back", id: "kits.back") { nav.rental = .desk }
        RentalButton(key: "kits.new", main: true) { nav.rental = .kit(nil) }
      }
      if app.currentKits.isEmpty { Text(S.t("kits.empty")).font(T.body).foregroundStyle(T.p.text) }
      ForEach(app.currentKits, id: \.id) { kit in
        Button { nav.rental = .kit(kit.id) } label: {
          CardBox {
            Text(kit.name).font(T.bodyBold).foregroundStyle(T.p.text)
              .frame(minHeight: T.size.touch, alignment: .leading)
          }
        }
        .buttonStyle(.plain)
      }
    }
  }
}
