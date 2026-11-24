import ReturnWitnessLogic
import SwiftUI

struct HistoryScreen: SwiftUI.View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @State private var search = ""

  var body: some SwiftUI.View {
    let tag = search.trimmingCharacters(in: .whitespacesAndNewlines)
    ScreenFrame(title: S.t("history.title"), titleID: "history.title") {
      RentalButton(key: "common.back") { nav.rental = .desk }
      RentalField(key: "history.search", text: $search, limit: app.assetTagLimit)
      if tag.isEmpty { closed } else { history(tag) }
    }
    .foregroundStyle(T.p.text)
  }

  @ViewBuilder private var closed: some SwiftUI.View {
    SectionTitle(S.t("history.closed"))
    if app.closedRentals.isEmpty { Text(S.t("history.empty")).font(T.body) }
    ForEach(app.closedRentals, id: \.id) { rental in
      let name = kitForRental(app.allKits, rental: rental)?.name
      Button { nav.rental = .packet(rental.id) } label: {
        CardBox {
          VStack(alignment: .leading, spacing: T.space.snug) {
            Text(name ?? S.t("rental.kit")).font(T.bodyBold)
            Text("\(S.t("rental.back_at")) \(Dates.saved(rental.backAt ?? rental.updatedAt))").font(T.small)
          }
        }
      }
      .buttonStyle(.plain)
      .disabled(name == nil)
    }
  }

  @ViewBuilder private func history(_ tag: String) -> some SwiftUI.View {
    let matches = app.tagHistory(tag)
    SectionTitle(S.t("history.marks"))
    if matches.isEmpty { Text(S.t("history.no_matches")).font(T.body) }
    ForEach(matches, id: \.mark.id) { match in
      CardBox {
        VStack(alignment: .leading, spacing: T.space.snug) {
          Text(match.part.label).font(T.bodyBold)
          Text(Dates.saved(match.mark.createdAt)).font(T.small)
          Text(S.t("mark.status.\(match.mark.status.rawValue)")).font(T.smallBold)
          Text(match.mark.text).font(T.body)
          if match.rental.state == .closed {
            RentalButton(key: "packet.title") { nav.rental = .packet(match.rental.id) }
          }
        }
      }
    }
  }
}
