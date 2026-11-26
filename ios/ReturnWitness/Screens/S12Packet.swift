import ReturnWitnessLogic
import SwiftUI

struct PacketScreen: SwiftUI.View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  let view: RentalView
  @State private var writing = false
  @State private var typing = false
  @State private var closing = ""
  @State private var busy = false
  @State private var draft: String?
  @State private var source: SourceChip.Side?
  @State private var send: AppModel.SendRequest?
  @State private var sendId: String?
  @State private var message: String?
  @State private var pdf: URL?
  @State private var work: Task<Void, Never>?

  var body: some SwiftUI.View {
    ScreenFrame(title: S.t("packet.title"), titleID: "packet.title",
                lead: HeaderLead(key: "home.title", id: "packet.home") { nav.rental = .desk }, subtitle: view.kit.name) {
      if let message { ErrorLine(text: S.t(message)) }
      preview
    } bar: {
      // Pair board, Save a copy and Open a copy are list rows in the screen; PDF and Share are pinned.
      RentalButtonRow {
        RentalButton(key: "packet.pdf", icon: T.icon.pdf) {
          pdf = app.packetPDF(view, draft: draft, closing: closing)
          message = pdf == nil ? "err.save" : nil
        }
        ShareLink(item: app.packetShareText(view, draft: draft, closing: closing)) { IconWords(key: "packet.share", icon: T.icon.share) }
          .buttonStyle(.sandbag)
          .accessibilityLabel(S.t("packet.share"))
      }
    }
    .foregroundStyle(T.p.text)
    .onChange(of: view.rental) { _, _ in clearDraft() }
    .onChange(of: view.observations) { _, _ in clearDraft() }
    .onChange(of: view.counts) { _, _ in clearDraft() }
    .onChange(of: view.marks) { _, _ in clearDraft() }
    .onChange(of: view.kit) { _, _ in clearDraft() }
    .onChange(of: app.settings) { _, _ in clearDraft() }
    .onDisappear { work?.cancel() }
    .sheet(item: $send) { request in
      SendSheet(request: request, onSend: {
        send = nil
        work = Task { await write(request) }
      }, onNotNow: {
        send = nil
        work = Task { await write() }
      })
    }
    .sheet(isPresented: Binding(get: { pdf != nil }, set: { if !$0 { pdf = nil } })) {
      if let pdf {
        ScreenFrame(title: S.t("packet.pdf"), close: { self.pdf = nil }) {
          ShareLink(item: pdf) { Text(S.t("packet.share")) }.buttonStyle(.sandbag)
        }
      }
    }
  }

  private var preview: some SwiftUI.View {
    let marks = view.marks.filter { $0.status == .unsure }
    let rental = view.rental
    let signaturesMissing = !closeGuard(rental.signed, closeReason: nil, rules: app.returnRules).ok
    return VStack(alignment: .leading, spacing: T.gap) {
      CardBox {
        VStack(alignment: .leading, spacing: T.space.snug) {
          SectionTitle(S.t("packet.preview"))
          Text(app.packetSummary(view, draft: draft, closing: closing)).font(T.body).textSelection(.enabled)
          if let source { SourceChip(side: source) }
          Button { writing.toggle() } label: { IconWords(key: "packet.write_summary", icon: T.icon.writeSummary) }
            .buttonStyle(SandbagButtonStyle(kind: .second))
            .fixedSize()
            .accessibilityLabel(S.t("packet.write_summary"))
            .accessibilityIdentifier("packet.write_summary")
            .padding(.top, T.space.tight)
          if writing {
            RentalButtonRow {
              RentalButton(key: "packet.on_device") { work = Task { await write() } }
              RentalButton(key: "packet.in_cloud") {
                if app.online, let request = app.packetRequest() { send = request }
                else { work = Task { await write() } }
              }
            }
            .disabled(busy)
          }
          if app.packetReadUnavailable {
            ReadModelCard(busy: busy) {
              typing = true
              clearDraft()
              message = nil
            }
          }
          if typing {
            RentalField(key: "packet.closing_note", text: $closing, limit: app.returnRules[.confirmedNoteMax], multiline: true)
          }
          if busy { ReadingMark(word: app.readingStatus(sendId: sendId)) }
        }
      }
      SectionTitle(S.t("packet.unresolved"))
      if view.counts.missing.isEmpty && marks.isEmpty && !signaturesMissing {
        Text(S.t("missing.none")).font(T.body)
      }
      ForEach(view.counts.missing, id: \.partId) { MissingCard(item: $0, compact: true) {} }
      ForEach(marks, id: \.id) { mark in
        CardBox {
          VStack(alignment: .leading, spacing: T.space.snug) {
            Text(S.t("mark.status.unsure")).font(T.smallBold)
            Text(mark.text).font(T.body)
          }
        }
      }
      if signaturesMissing {
        let result = closeGuard(rental.signed, closeReason: rental.closeReason, rules: app.returnRules)
        Text(S.t("reason.\(result.reason.rawValue)")).font(T.body)
      }
      ListCard {
        ListRow(name: S.t("pair.title"), icon: T.icon.pairBoard) { nav.rental = .pair(view.rental.id) }
          .accessibilityIdentifier("pair.title")
        ListRow(name: S.t("packet.save_copy"), icon: T.icon.saveCopy) { nav.sheet = .saveCopy }
          .accessibilityIdentifier("packet.save_copy")
        ListRow(name: S.t("packet.open_copy"), icon: T.icon.openFolder) { nav.sheet = .restore }
          .accessibilityIdentifier("packet.open_copy")
      }
      if let reason = rental.closeReason {
        CardBox {
          VStack(alignment: .leading, spacing: T.space.snug) {
            Text(S.t("packet.close_reason")).font(T.smallBold)
            Text(reason).font(T.body)
          }
        }
      }
      ForEach(Phase.allCases, id: \.self) { phase in
        SectionTitle(S.t("sign.\(phase.rawValue)"))
        HStack(alignment: .top, spacing: T.space.snug) {
          ForEach(SigningParty.allCases, id: \.self) { party in
            signature(rental, phase: phase, party: party)
          }
        }
      }
      SectionTitle(S.t("pair.title"))
      if view.pairs.isEmpty { Text(S.t("pair.no_pair")).font(T.body) }
      ForEach(Array(view.pairs.enumerated()), id: \.offset) { _, pair in PairRow(rental: view, pair: pair) }
    }
  }

  private func signature(_ rental: Rental, phase: Phase, party: SigningParty) -> some SwiftUI.View {
    CardBox {
      VStack(alignment: .leading, spacing: T.space.snug) {
        let key = "sign.\(party.rawValue)"
        Text(S.t(key)).font(T.smallBold)
        if let stamp = party.stamp(in: rental.signed, phase: phase) {
          Text(Dates.saved(stamp)).font(T.small)
          EvidencePicture(data: app.evidence(Evidence.signature(rental.id, phase: phase, party: party)), key: key, height: 120)
        } else {
          Text(S.t("sign.not_signed")).font(T.small)
        }
      }
    }
  }

  private func clearDraft() {
    draft = nil
    source = nil
  }

  private func write(_ request: AppModel.SendRequest? = nil) async {
    busy = true
    sendId = request?.id.uuidString.lowercased()
    message = nil
    defer {
      sendId = nil
      busy = false
    }
    let (answer, reason) = await app.writePacket(view, approved: request)
    guard !Task.isCancelled, answer != nil || reason != nil else { return }
    if answer != nil {
      typing = false
      closing = ""
    }
    draft = answer?.value["body"]?.text
    source = answer?.chip
    message = reason.map { "reason.\($0.rawValue)" }
  }
}
