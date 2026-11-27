import HybridKit
import SwiftUI
import UIKit

struct SendSheet: View {
  @Environment(AppModel.self) private var app
  let request: AppModel.SendRequest
  let onSend: () -> Void
  let onNotNow: () -> Void
  @State private var saveFailed = false
  /// A picture goes up only after the person has looked at it and ticked that it holds nothing personal.
  @State private var imageTicked = false

  private var pictures: [(id: Int, image: UIImage)] {
    request.files.enumerated().compactMap { index, file in
      file.mimeType.hasPrefix("image/") ? UIImage(data: file.data).map { (index, $0) } : nil
    }
  }

  var body: some View {
    ScreenFrame(title: S.t("up.title"), close: onNotNow, closeLabel: S.t("up.not_now"),
                pinBarAtAccessibilitySizes: true) {
      Text(request.title).font(T.bodyBold).foregroundStyle(T.p.text)
      // The chips wrap to the next line, and each one wraps its words, so a long model name is never cut.
      FlowLayout(spacing: T.gap) {
        ChipView(text: request.modelName, kind: .cloud, icon: T.icon.cloud, wraps: true)
        ChipView(text: Bytes.text(request.text.utf8.count + request.files.reduce(0) { $0 + $1.data.count }), wraps: true)
      }
      if request.partPreviews.isEmpty {
        SectionTitle(S.t("up.text_exact"))
        exactText
      } else {
        SectionTitle(S.t("up.part_notes"))
        ForEach(Array(request.partPreviews.enumerated()), id: \.offset) { _, part in
          VStack(alignment: .leading, spacing: T.space.snug) {
            Text(part.label).font(T.bodyBold)
            if part.out.isEmpty && part.back.isEmpty {
              Text(S.t("up.no_part_notes")).font(T.small)
            } else {
              notes(part.out, key: "pair.out")
              notes(part.back, key: "pair.back")
            }
          }
          .foregroundStyle(T.p.text)
        }
        DisclosureGroup(S.t("up.show_exact")) { exactText }
      }
      ForEach(pictures, id: \.id) { picture in
        Image(uiImage: picture.image).resizable().scaledToFit()
          .frame(maxWidth: .infinity, maxHeight: 320)
          .accessibilityLabel(S.t("up.exact_picture"))
          .accessibilityIdentifier("up.image")
        Text("\(Int(picture.image.size.width * picture.image.scale)) x \(Int(picture.image.size.height * picture.image.scale))")
          .font(T.moneyFine).foregroundStyle(T.p.text)
      }
      if !request.files.isEmpty {
        Toggle(S.t("up.image_tick"), isOn: $imageTicked)
          .font(T.body).foregroundStyle(T.p.text)
          .accessibilityIdentifier("up.image_tick")
      }
      if saveFailed { ErrorLine(text: S.t("up.save_failed")) }
    } bar: {
      VStack(spacing: T.gap) {
        MainButton(title: S.t("up.send"), id: "up.send",
                   why: app.online || request.canQueueOffline ? app.cloudBlock(text: request.text) : S.t("chip.offline"),
                   held: !request.files.isEmpty && !imageTicked) {
          if app.recordSend(request) { onSend() } else { saveFailed = true }
        }
        Button(S.t("up.not_now"), action: onNotNow).buttonStyle(.sandbagSecond)
          .accessibilityIdentifier("up.not_now")
      }
    }
    .interactiveDismissDisabled()
  }

  private var exactText: some View {
    Text(request.text).font(T.body).foregroundStyle(T.p.text).textSelection(.enabled)
  }

  @ViewBuilder private func notes(_ lines: [String], key: String) -> some View {
    if !lines.isEmpty {
      VStack(alignment: .leading, spacing: T.space.hair) {
        Text(S.t(key)).font(T.smallBold)
        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in Text(line).font(T.body) }
      }
    }
  }
}

struct CountryMenu: View {
  @Environment(AppModel.self) private var app
  @Binding var country: String?

  var body: some View {
    FieldBox(label: S.t("up.country")) {
      Menu {
        ForEach(app.cloudCountries, id: \.self) { code in Button(AppModel.countryName(code)) { country = code } }
        Divider()
        ForEach(Locale.Region.isoRegions.map(\.identifier).filter { $0.count == 2 && !app.cloudCountries.contains($0) }
          .sorted { AppModel.countryName($0) < AppModel.countryName($1) }, id: \.self) { code in
          Button(AppModel.countryName(code)) { country = code }
        }
      } label: {
        HStack {
          Text(country.map(AppModel.countryName) ?? S.t("up.pick_country")).font(T.bodyBold)
          Spacer()
          SymbolIcon(T.icon.chevronDown, scale: T.iconSize.chip)
        }
        .foregroundStyle(T.p.text)
        .frame(minHeight: T.size.touch)
      }
    }
  }
}

struct PreviewScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @State private var tab = 0

  var body: some View {
    ScreenFrame(title: S.t("up.title"), close: { nav.close() }) {
      Picker(S.t("up.title"), selection: $tab) {
        Text(S.t("up.model")).tag(0)
        Text(S.t("up.tab_sync")).tag(1)
      }
      .pickerStyle(.segmented)
      .accessibilityLabel(S.t("up.title"))
      if tab == 0 { model } else { sync }
    }
    .task { await app.refreshLedger() }
  }

  private var model: some View {
    VStack(alignment: .leading, spacing: T.gap) {
      Text(S.t("up.sent_total", ["n": Bytes.text(app.bytesUp)])).font(T.moneyTotal)
      Text(S.t("up.content_size")).font(T.small)
      SectionTitle(S.t("up.last_sends", ["n": AppModel.payloadLimit]))
      if app.payloads.isEmpty { Text(S.t("up.nothing")).font(T.body) }
      ForEach(app.payloads.prefix(AppModel.payloadLimit)) { payload in
        CardBox {
          VStack(alignment: .leading, spacing: T.space.tight) {
            HStack {
              Text(app.featureWords(payload.feature)).font(T.smallBold)
              Spacer()
              Text(Bytes.text(payload.contentBytes)).font(T.moneyNote)
            }
            Text(payload.at).font(T.moneyFine)
            Text(payload.displayText).font(T.small).lineLimit(3)
          }
        }
      }
    }
    .foregroundStyle(T.p.text)
  }

  private var sync: some View {
    VStack(alignment: .leading, spacing: T.gap) {
      Text(S.t(app.consent.syncOn ? "up.sync_on" : "up.sync_off")).font(T.body)
      Text(S.t("up.sync_what")).font(T.small)
      if let workspace = app.workspace { Text(workspace.name).font(T.bodyBold) }
    }
    .foregroundStyle(T.p.text)
  }
}
