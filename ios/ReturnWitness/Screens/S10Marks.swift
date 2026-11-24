import ReturnWitnessLogic
import SwiftUI

struct MarksScreen: SwiftUI.View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  let view: RentalView
  @State private var failed = false

  var body: some SwiftUI.View {
    let id = view.rental.id
    let rows = view.marks.filter { $0.firstSeen == .back }
    let reviewing = view.rental.state == .back
    ScreenFrame(title: S.t("marks.title"), titleID: "marks.title", lead: HeaderLead(key: "common.back") { nav.rental = .missing(id) }) {
      if failed { ErrorLine(text: S.t("err.save")) }
      if rows.isEmpty { Text(S.t("marks.empty")).font(T.body) }
      ForEach(rows, id: \.id) { mark in
        CardBox {
          VStack(alignment: .leading, spacing: T.space.snug) {
            if let part = view.kit.parts.first(where: { $0.partId == mark.partId }) {
              Text(part.label).font(T.bodyBold)
            }
            StateChip(text: "\(S.t("mark.kind.\(mark.kind.rawValue)")) \(mark.text)", kind: .mark)
            if reviewing {
              FlowLayout(spacing: T.space.snug) {
                ForEach(MarkStatus.allCases, id: \.self) { status in
                  Button(S.t("mark.status.\(status.rawValue)")) {
                    failed = !app.reviewMark(mark, status: status)
                  }
                  .buttonStyle(QuietButtonStyle())
                  .background(RoundedRectangle(cornerRadius: T.radius.field).fill(status == mark.status ? T.p.raised : Color.clear))
                  .accessibilityAddTraits(status == mark.status ? .isSelected : [])
                }
              }
            } else {
              Text(S.t("mark.status.\(mark.status.rawValue)")).font(T.bodyBold)
            }
          }
        }
      }
    } bar: {
      RentalButton(key: "common.next", id: "marks.next", main: true, icon: T.icon.forward, iconAfter: true) {
        nav.rental = reviewing ? .sign(id) : .packet(id)
      }
    }
    .foregroundStyle(T.p.text)
  }
}
