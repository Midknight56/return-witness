import ReturnWitnessLogic
import SwiftUI

struct PairScreen: SwiftUI.View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  let view: RentalView
  @State private var index = 0
  @State private var zoom = false
  @State private var busy = false
  @State private var send: AppModel.SendRequest?
  @State private var source: SourceChip.Side?
  @State private var message: String?
  @State private var work: Task<Void, Never>?

  var body: some SwiftUI.View {
    let pairs = view.pairs
    let selected = pairs.isEmpty ? nil : pairs[min(index, pairs.count - 1)]
    let id = view.rental.id
    ScreenFrame(title: S.t("pair.title"), titleID: "pair.title") {
      HStack(spacing: T.gap) {
        RentalButton(key: "common.back") { nav.rental = view.rental.route }
        RentalButton(key: "pair.zoom") { zoom = true }.disabled(selected == nil)
        RentalButton(key: "pair.print") { RentalPrint.present(app.pairDocument(view, pairs: selected.map { [$0] } ?? [])) }
      }
      if let selected { PairRow(kit: view.kit, pair: selected) }
      else { Text(S.t("pair.no_pair")).font(T.body) }
      HStack(spacing: T.gap) {
        RentalButton(key: "pair.previous") { index = max(0, min(index, pairs.count - 1) - 1) }.disabled(index == 0)
        RentalButton(key: "pair.next") { index += 1 }.disabled(index + 1 >= pairs.count)
      }
      if view.rental.state == .back {
        HStack(spacing: T.gap) {
          RentalButton(key: "compare.part") {
            if let selected { work = Task { await compare(selected) } }
          }
          .disabled(busy || selected?.back?.confirmed.note.isEmpty != false)
          RentalButton(key: "compare.kit") {
            message = nil
            if let request = app.kitCompareRequest(id) { send = request }
            else { message = "reason.kit_compare_refused" }
          }
          .disabled(busy || app.kitCompareWaiting(id))
        }
        if app.kitCompareWaiting(id) {
          WaitCard(title: S.t("ledger.waiting"), line: app.online ? nil : S.t("wait.signal"))
        }
        if busy { ReadingMark() }
        if let message { ErrorLine(text: S.t(message)) }
        if let source { SourceChip(side: source) }
      }
      RentalButton(key: "missing.title", id: "pair.missing", main: true) { nav.rental = .missing(id) }
    }
    .foregroundStyle(T.p.text)
    .onDisappear { work?.cancel() }
    .sheet(isPresented: $zoom) {
      ScreenFrame(title: S.t("pair.zoom"), close: { zoom = false }) {
        if let selected { PairRow(kit: view.kit, pair: selected, enlarged: true) }
      }
    }
    .sheet(item: $send) { request in
      SendSheet(request: request, onSend: {
        send = nil
        Task {
          if await app.queueKitCompare(id, request: request) { await app.runQueue() }
          else { message = "reason.kit_compare_refused" }
        }
      }, onNotNow: {
        send = nil
        message = "reason.kit_compare_refused"
      })
    }
  }

  private func compare(_ selected: ObservationPair) async {
    busy = true
    message = nil
    source = nil
    defer { busy = false }
    let answer = await app.comparePart(view.rental.id, pair: selected)
    guard !Task.isCancelled else { return }
    if let answer { source = answer.chip } else { message = "reason.part_compare_refused" }
  }
}

struct PairRow: SwiftUI.View {
  @Environment(AppModel.self) private var app
  let kit: Kit
  let pair: ObservationPair
  var enlarged = false

  var body: some SwiftUI.View {
    VStack(alignment: .leading, spacing: T.gap) {
      Text(kit.parts.first { $0.partId == pair.partId }?.label ?? S.t("capture.object"))
        .font(T.bodyBold)
      Text(S.t("view.\(pair.view.rawValue)")).font(T.small)
      if enlarged {
        side(pair.out, phase: .out)
        side(pair.back, phase: .back)
      } else {
        HStack(alignment: .top, spacing: T.space.snug) {
          side(pair.out, phase: .out)
          side(pair.back, phase: .back)
        }
      }
    }
  }

  private func side(_ row: PartObservation?, phase: Phase) -> some SwiftUI.View {
    CardBox {
      VStack(alignment: .leading, spacing: T.space.snug) {
        SectionTitle(S.t("pair.\(phase.rawValue)"))
        if let row {
          EvidencePicture(data: row.photoLocalId.flatMap { app.evidence(Evidence.picture($0)) },
                          key: "pair.\(phase.rawValue)", height: enlarged ? 420 : 180)
          if !row.confirmed.labelText.isEmpty { Text(row.confirmed.labelText).font(T.bodyBold) }
          if !row.confirmed.note.isEmpty { Text(row.confirmed.note).font(T.body) }
          Text("\(S.t(row.confirmed.present ? "capture.present" : "capture.absent")) \(row.confirmed.count)").font(T.small)
        } else {
          Text(S.t("pair.no_\(phase.rawValue)")).font(T.small)
        }
      }
    }
  }
}
