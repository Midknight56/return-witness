import ReturnWitnessLogic
import SwiftUI

struct KitScreen: SwiftUI.View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  let kit: Kit?
  @State private var name: String
  @State private var parts: [Part]
  @State private var failed = false

  init(kit: Kit?) {
    self.kit = kit
    _name = State(initialValue: kit?.name ?? "")
    _parts = State(initialValue: kit?.parts ?? [Self.newPart()])
  }

  private static func newPart() -> Part {
    Part(partId: Dates.newId(), label: "", qty: 1, views: [.front])
  }

  var body: some SwiftUI.View {
    let title = kit == nil ? "kit.new_title" : "kit.edit_title"
    ScreenFrame(title: S.t(title), titleID: title, lead: HeaderLead(key: "common.cancel", id: "kit.cancel") { nav.rental = .kits }) {
      if let kit, app.rentals.contains(where: { $0.state != .closed && kitForRental([kit], rental: $0) != nil }) {
        Text(S.t("kit.in_use")).font(T.body)
      }
      RentalField(key: "kit.name", text: $name, limit: app.returnRules[.kitNameMax])
      SectionTitle(S.t("kit.parts"))
      ForEach($parts, id: \.partId) { $part in
        partFields($part)
      }
      RentalButton(key: "kit.add_part") { parts.append(Self.newPart()) }
        .disabled(parts.count >= app.returnRules[.partCountMax])
      if failed { ErrorLine(text: S.t("err.save")) }
    } bar: {
      RentalButton(key: "kit.save", main: true) {
        if app.saveKit(name: name, parts: parts, editing: kit?.id) != nil { nav.rental = .kits } else { failed = true }
      }
      .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || parts.contains { $0.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
    }
    .foregroundStyle(T.p.text)
  }

  private func partFields(_ part: Binding<Part>) -> some SwiftUI.View {
    CardBox {
      VStack(alignment: .leading, spacing: T.gap) {
        RentalField(key: "kit.part_label", text: part.label, limit: app.partLabelLimit)
        Stepper(value: part.qty, in: app.returnRules[.partQtyMin]...app.returnRules[.partQtyMax]) {
          Text("\(S.t("kit.quantity")) \(part.wrappedValue.qty)").font(T.body)
        }
        RentalField(key: "kit.asset_tag", text: Binding(
          get: { part.wrappedValue.assetTag ?? "" }, set: { part.wrappedValue.assetTag = $0 }
        ), limit: app.assetTagLimit)
        SectionTitle(S.t("kit.views"))
        FlowLayout(spacing: T.gap) {
          ForEach(ReturnWitnessLogic.View.allCases, id: \.self) { angle in
            let selected = part.wrappedValue.views.contains(angle)
            Button(S.t("view.\(angle.rawValue)")) {
              if selected { part.wrappedValue.views.removeAll { $0 == angle } }
              else { part.wrappedValue.views.append(angle) }
            }
            .buttonStyle(QuietButtonStyle())
            .background(RoundedRectangle(cornerRadius: T.radius.field).fill(selected ? T.p.raised : Color.clear))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .disabled(selected && part.wrappedValue.views.count == 1)
          }
        }
        RentalButton(key: "kit.remove_part") {
          let id = part.wrappedValue.partId
          parts.removeAll { $0.partId == id }
        }
        .disabled(parts.count <= app.returnRules[.partCountMin])
      }
    }
  }
}
