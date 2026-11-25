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
    ScreenFrame(title: S.t("missing.title"), titleID: "missing.title",
                lead: HeaderLead(key: "common.back") { nav.rental = .pair(id) }) {
      if let found {
        CardBox {
          VStack(alignment: .leading, spacing: T.space.tight) {
            Text(S.t("missing.found_late")).font(T.bodyBold)
            Text(found).font(T.body)
          }
        }
      }
      let counts = view.counts.counts
      let skippedBack = view.skippedParts.filter { $0.phase == .back }.reduce(0) { $0 + $1.part.qty }
      CardBox {
        VStack(alignment: .leading, spacing: T.gap) {
          // Three counts side by side; they wrap when the text is large.
          FlowLayout(spacing: T.gap) {
            count("missing.expected", counts.expected)
            count("missing.counted_out", counts.out)
            count("missing.counted_back", counts.back, short: !view.counts.missing.isEmpty)
          }
          if counts.expected > 0 { FoamTray(expected: counts.expected, back: counts.back, skipped: skippedBack) }
        }
      }
      let skippedLines = view.skippedLines
      if view.counts.missing.isEmpty && skippedLines.isEmpty { Text(S.t("missing.none")).font(T.body) }
      ForEach(Array(skippedLines.enumerated()), id: \.offset) { _, line in
        CardBox { Text(line).font(T.body) }
      }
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
    } bar: {
      RentalButton(key: "common.next", id: "missing.next", main: true, icon: T.icon.forward, iconAfter: true) {
        nav.rental = .marks(id)
      }
    }
    .foregroundStyle(T.p.text)
  }

  /// A large count over its label. A short count is in the missing colour with the error icon.
  private func count(_ key: String, _ total: Int, short: Bool = false) -> some SwiftUI.View {
    VStack(alignment: .leading, spacing: T.space.hair) {
      HStack(alignment: .firstTextBaseline, spacing: T.space.tight) {
        Text(total.formatted()).font(T.hero).minimumScaleFactor(0.5).lineLimit(1)
        if short { SymbolIcon(T.icon.missing) }
      }
      Text(S.t(key)).font(T.label).foregroundStyle(short ? T.p.missing : T.p.secondText)
    }
    .foregroundStyle(short ? T.p.missing : T.p.text)
    .frame(minWidth: 80, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

struct MissingCard<Content: SwiftUI.View>: SwiftUI.View {
  let item: MissingPart
  /// On one line with the name (the packet's open items).
  var compact = false
  @ViewBuilder var content: () -> Content

  var body: some SwiftUI.View {
    // A missing part is a dashed magenta slot with its words and the error icon.
    VStack(alignment: .leading, spacing: T.space.snug) {
      ViewThatFits(in: .horizontal) {
        HStack(alignment: .firstTextBaseline, spacing: T.gap) {
          Text(item.label).font(T.row).fixedSize()
          Spacer(minLength: 0)
          if compact { MissingWords(text: S.t("missing.line", ["n": item.missing])) }
        }
        VStack(alignment: .leading, spacing: T.space.snug) {
          Text(item.label).font(T.row).fixedSize(horizontal: false, vertical: true)
          if compact { MissingWords(text: S.t("missing.line", ["n": item.missing])) }
        }
      }
      if !compact { MissingWords(text: S.t("missing.line", ["n": item.missing])) }
      content()
    }
    .padding(T.gap)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(RoundedRectangle(cornerRadius: T.radius.card).fill(T.p.surface))
    .overlay(RoundedRectangle(cornerRadius: T.radius.card)
      .strokeBorder(T.p.missing, style: StrokeStyle(lineWidth: T.stroke.edge, dash: T.stroke.dash)))
  }
}
