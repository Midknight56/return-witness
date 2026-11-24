import ReturnWitnessLogic
import SwiftUI

struct MissingScreen: SwiftUI.View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  let view: RentalView
  @State private var item: MissingPart?
  @State private var note = ""
  @State private var found: String?
  @State private var failed = false

  var body: some SwiftUI.View {
    let id = view.rental.id
    ScreenFrame(title: S.t("missing.title"), titleID: "missing.title") {
      RentalButton(key: "common.back") { nav.rental = .pair(id) }
      if let found {
        CardBox {
          VStack(alignment: .leading, spacing: T.space.tight) {
            Text(S.t("missing.found_late")).font(T.bodyBold)
            Text(found).font(T.body)
          }
        }
      }
      CardBox {
        VStack(alignment: .leading, spacing: T.gap) {
          count("missing.expected", view.counts.counts.expected)
          count("missing.counted_out", view.counts.counts.out)
          count("missing.counted_back", view.counts.counts.back)
        }
      }
      if view.counts.missing.isEmpty { Text(S.t("missing.none")).font(T.body) }
      ForEach(view.counts.missing, id: \.partId) { row in
        MissingCard(item: row) {
          if view.rental.state == .back {
            RentalButton(key: "missing.mark_found_late") {
              item = row
              note = ""
              failed = false
            }
          }
        }
      }
      if let item {
        CardBox {
          VStack(alignment: .leading, spacing: T.gap) {
            Text(item.label).font(T.bodyBold)
            RentalField(key: "missing.found_note", text: $note, limit: app.returnRules[.confirmedNoteMax], multiline: true)
            if failed { ErrorLine(text: S.t("err.save")) }
            RentalButton(key: "missing.found_late", main: true) {
              if app.foundLate(id, part: item.partId, note: note) {
                found = item.label
                self.item = nil
              } else { failed = true }
            }
            .disabled(note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            RentalButton(key: "common.cancel") { self.item = nil }
          }
        }
      }
      RentalButton(key: "common.next", id: "missing.next", main: true) { nav.rental = .marks(id) }
    }
    .foregroundStyle(T.p.text)
  }

  private func count(_ key: String, _ total: Int) -> some SwiftUI.View {
    HStack {
      Text(S.t(key)).font(T.body)
      Spacer()
      Text(total.formatted()).font(T.moneyNote)
    }
  }
}

struct MissingCard<Content: SwiftUI.View>: SwiftUI.View {
  let item: MissingPart
  @ViewBuilder var content: () -> Content

  var body: some SwiftUI.View {
    CardBox {
      VStack(alignment: .leading, spacing: T.space.snug) {
        Text(item.label).font(T.bodyBold)
        Text(S.t("missing.line", ["n": item.missing])).font(T.body).foregroundStyle(T.p.error)
        content()
      }
    }
    .overlay(RoundedRectangle(cornerRadius: T.radius.card)
      .strokeBorder(T.p.error, style: StrokeStyle(lineWidth: T.stroke.hairline, dash: [4, 4])))
  }
}
