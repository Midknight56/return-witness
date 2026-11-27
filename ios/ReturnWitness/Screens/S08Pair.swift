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
  @State private var notices: [String] = []
  @State private var work: Task<Void, Never>?

  var body: some SwiftUI.View {
    let pairs = view.pairs
    let selected = pairs.isEmpty ? nil : pairs[min(index, pairs.count - 1)]
    let id = view.rental.id
    let tools = HStack(spacing: T.gap) {
      SmallOutlineButton(key: "pair.zoom", icon: T.icon.zoom) { zoom = true }.disabled(selected == nil)
      SmallOutlineButton(key: "pair.print", icon: T.icon.print) {
        RentalPrint.present(app.pairDocument(view, pairs: selected.map { [$0] } ?? []))
      }
    }
    ScreenFrame(title: S.t("pair.title"), titleID: "pair.title",
                lead: HeaderLead(key: "common.back") { nav.rental = view.rental.route }, accessory: AnyView(tools)) {
      CardBox {
        VStack(alignment: .leading, spacing: T.gap) {
          if let selected { PairRow(rental: view, pair: selected) }
          else { Text(S.t("pair.no_pair")).font(T.body) }
          Rectangle().fill(T.p.hair).frame(height: T.size.hairline).accessibilityHidden(true)
          StepRow {
            StepButton(key: "pair.previous") { index = max(0, min(index, pairs.count - 1) - 1) }.disabled(index == 0)
          } next: {
            StepButton(key: "pair.next", forward: true) { index += 1 }.disabled(index + 1 >= pairs.count)
          }
        }
      }
      if view.rental.state == .back {
        RentalButtonRow {
          RentalButton(key: "compare.part") {
            if let selected { work = Task { await compare(selected) } }
          }
          .disabled(busy || selected?.back.map { !view.skips.isNotCounted($0) && !$0.confirmed.note.isEmpty } != true)
          RentalButton(key: "compare.kit") {
            message = nil
            notices = []
            if let request = app.kitCompareRequest(id) { send = request }
            else if !app.pairReadUnavailable(id) { message = "reason.kit_compare_refused" }
          }
          .disabled(busy || app.kitCompareWaiting(id))
        }
        if app.pairReadUnavailable(id) {
          ReadModelCard(busy: busy) {
            nav.rental = .typeBack(id, part: selected?.partId, angle: selected?.view)
          }
        }
        if app.kitCompareWaiting(id) {
          WaitCard(title: app.kitCompareCredentialWait(forRental: id) ?? S.t("ledger.waiting"),
                   line: app.online ? nil : S.t("wait.signal"))
        } else if let completion = app.kitCompareCompletion(id) {
          Text(completion).font(T.body).foregroundStyle(T.p.text)
        }
        if busy { ReadingMark() }
        if let message { ErrorLine(text: S.t(message)) }
        ReadNotices(notices: notices)
        if let source { SourceChip(side: source) }
      }
    } bar: {
      RentalButton(key: "missing.title", id: "pair.missing", main: true, icon: T.icon.forward, iconAfter: true) {
        nav.rental = .missing(id)
      }
    }
    .foregroundStyle(T.p.text)
    .onChange(of: index) { _, _ in notices = [] }
    .onDisappear { work?.cancel() }
    .sheet(isPresented: $zoom) {
      ScreenFrame(title: S.t("pair.zoom"), close: { zoom = false }) {
        if let selected { PairRow(rental: view, pair: selected, enlarged: true) }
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
    notices = []
    source = nil
    defer { busy = false }
    let requestedIndex = index
    let answer = await app.comparePart(view.rental.id, pair: selected)
    guard !Task.isCancelled, index == requestedIndex else { return }
    if let answer {
      source = answer.chip
      notices = answer.notices
    } else if app.gateState == .ready {
      message = "reason.part_compare_refused"
    }
  }
}

struct PairRow: SwiftUI.View {
  @Environment(AppModel.self) private var app
  let rental: RentalView
  let pair: ObservationPair
  var enlarged = false

  var body: some SwiftUI.View {
    VStack(alignment: .leading, spacing: T.gap) {
      HStack(alignment: .firstTextBaseline, spacing: T.gap) {
        Text(rental.kit.parts.first { $0.partId == pair.partId }?.label ?? S.t("capture.object"))
          .font(T.row).fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
        ViewTag(text: S.t("view.\(pair.view.rawValue)"))
      }
      // Out and Back sit side by side as two slots, and stack when the text is large.
      if enlarged {
        side(pair.out, phase: .out)
        side(pair.back, phase: .back)
      } else {
        ViewThatFits(in: .horizontal) {
          HStack(alignment: .top, spacing: T.space.cozy) {
            side(pair.out, phase: .out)
            side(pair.back, phase: .back)
          }
          VStack(alignment: .leading, spacing: T.space.cozy) {
            side(pair.out, phase: .out)
            side(pair.back, phase: .back)
          }
        }
      }
    }
  }

  private func side(_ row: PartObservation?, phase: Phase) -> some SwiftUI.View {
    FoamSlot {
      VStack(alignment: .leading, spacing: T.space.snug) {
        Text(S.t("pair.\(phase.rawValue)")).font(T.headFont(17, .bold)).textCase(.uppercase)
          .tracking(T.caps(17)).foregroundStyle(T.p.secondText).accessibilityLabel(S.t("pair.\(phase.rawValue)"))
        if let row, rental.skips.isNotCounted(row) {
          Text(S.t("capture.skipped")).font(T.small).foregroundStyle(T.p.secondText)
        } else if let row {
          EvidencePicture(data: row.photoLocalId.flatMap { app.evidence(Evidence.picture($0)) },
                          key: "pair.\(phase.rawValue)", height: enlarged ? 420 : 180)
          if !row.confirmed.labelText.isEmpty { Text(row.confirmed.labelText).font(T.bodyBold) }
          if !row.confirmed.note.isEmpty { StateChip(text: row.confirmed.note, kind: .mark) }
          let state = "\(S.t(row.confirmed.present ? "capture.present" : "capture.absent")) \(row.confirmed.count)"
          if row.confirmed.present { StateChip(text: state) }
          else { MissingWords(text: state) }
        } else {
          Text(S.t("pair.no_\(phase.rawValue)")).font(T.small).foregroundStyle(T.p.secondText)
        }
      }
      .frame(minWidth: 120, alignment: .leading)
    }
  }
}
