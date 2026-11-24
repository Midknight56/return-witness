import SwiftUI

struct SetupScreen: View {
  @Environment(AppModel.self) private var app
  var done: () -> Void
  @State private var name = ""
  @State private var starterID = ""
  @State private var saveFailed = false

  var body: some View {
    let kits = app.starterKits
    let starter = kits.first { $0.id == starterID } ?? kits.first
    ScreenFrame(title: S.t("shop_setup.title"), titleID: "shop_setup.title", close: nil) {
      HintField(label: S.t("shop_setup.shop_name"), hint: S.nameHint, text: $name, error: tooLong)
        .accessibilityIdentifier("setup.name")
        .accessibilityHint(tooLong ?? "")
        .pointTarget("setup.name")
      FieldBox(label: S.t("shop_setup.starter_kit")) {
        Picker(S.t("shop_setup.starter_kit"), selection: Binding(
          get: { starter?.id ?? "" }, set: { starterID = $0 }
        )) {
          ForEach(kits, id: \.id) { kit in Text(kit.name).tag(kit.id) }
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("shop_setup.starter_kit")
      }
      Text(S.t("shop_setup.first_run")).font(T.small).foregroundStyle(T.p.secondText)
      if saveFailed { ErrorLine(text: S.t("setup.save_failed")) }
      // A name that is too long shows its error under the field, so the button is only greyed (held).
      MainButton(title: S.t("shop_setup.start"), id: "setup.start", why: missing, held: tooLong != nil || starter == nil) {
        if let starter, app.startShop(name: name, starter: starter) { done() } else { saveFailed = true }
      }
    }
  }

  /// The same limit as maxLength on the name in shared/schemas/workspace.schema.json.
  static let nameLimit = 60

  private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var missing: String? { trimmed.isEmpty ? S.t("setup.name_required") : nil }
  private var tooLong: String? { trimmed.count > Self.nameLimit ? S.t("setup.name_too_long") : nil }
}
