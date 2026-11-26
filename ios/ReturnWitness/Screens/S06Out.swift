import HybridKit
import PhotosUI
import ReturnWitnessLogic
import SwiftUI
import UIKit

struct CaptureScreen: SwiftUI.View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  let view: RentalView
  let phase: Phase
  var typing = false
  var typedPart: String?
  var typedAngle: ReturnWitnessLogic.View?
  @State private var index: Int?
  @State private var failed = false

  private var id: String { view.rental.id }
  private var inPhase: Bool { view.rental.state.rawValue == phase.rawValue }

  var body: some SwiftUI.View {
    let title = phase == .out ? "capture.out_title" : "capture.back_title"
    let pairs = view.pairs
    let slots = view.kit.parts.flatMap { part in
      part.views.map { angle in
        let pair = pairs.first { $0.partId == part.partId && $0.view == angle }
        return (part: part, angle: angle, old: phase == .out ? pair?.out : pair?.back, out: pair?.out)
      }
    }
    let typedPosition = typing ? slots.firstIndex { $0.part.partId == typedPart && $0.angle == typedAngle } : nil
    let position = index ?? typedPosition ?? slots.firstIndex(where: { $0.old == nil }) ?? slots.count
    ScreenFrame(title: S.t(title), titleID: title, lead: HeaderLead(key: "home.title") { nav.rental = .desk }) {
      if inPhase {
        if failed { ErrorLine(text: S.t("err.save")) }
        if slots.indices.contains(position) {
          let slot = slots[position]
          CaptureSlot(rental: view, phase: phase, part: slot.part, angle: slot.angle, old: slot.old, out: slot.out,
                      typing: typing && index == nil) {
            if position + 1 < slots.count { index = position + 1 }
            else { nav.rental = phase == .out ? .sign(id) : .pair(id) }
          }
          .id(position)
        }
        StepRow {
          StepButton(key: "pair.previous") { index = min(position - 1, slots.count - 1) }.disabled(position <= 0)
        } next: {
          if slots.indices.contains(position) {
            StepButton(key: "pair.next", forward: true) { index = position + 1 }.disabled(position + 1 >= slots.count)
          }
        }
      }
    } bar: {
      // The next step is pinned: sign, and check back in (or the pair board once the kit is back).
      RentalButtonRow {
        if inPhase {
          if phase == .out {
            RentalButton(key: "capture.back_title", id: "capture.start_return") {
              if app.startReturn(id) { nav.rental = .back(id) } else { failed = true }
            }
            RentalButton(key: "sign.out", main: true, icon: T.icon.sign) { nav.rental = .sign(id) }
          } else {
            RentalButton(key: "sign.back", icon: T.icon.sign) { nav.rental = .sign(id) }
            RentalButton(key: "pair.title", id: "capture.pairs", main: true, icon: T.icon.pairBoard) { nav.rental = .pair(id) }
          }
        } else {
          RentalButton(key: "rental.open", main: true) { nav.rental = view.rental.route }
        }
      }
    }
  }
}

private struct CaptureSlot: SwiftUI.View {
  private enum Mode { case type, skip, picture }
  private struct Suggested {
    var partId: String
    let text: String
    let kind: MarkKind
    var picked = true
    var fromPicture = false
  }

  @Environment(AppModel.self) private var app
  let rental: RentalView
  let phase: Phase
  let part: Part
  let angle: ReturnWitnessLogic.View
  let old: PartObservation?
  let out: PartObservation?
  let advance: () -> Void
  @State private var mode: Mode?
  @State private var label: String
  @State private var note: String
  @State private var count: Int
  @State private var present: Bool
  @State private var proposal: PictureProposal?
  @State private var proposalSide: Side
  @State private var source: SourceChip.Side?
  @State private var photo: FilePart?
  @State private var marks: [Suggested] = []
  @State private var typedMark = ""
  @State private var skip = ""
  @State private var message: String?
  @State private var notices: [String] = []
  @State private var busy = false
  @State private var picking = false
  @State private var camera = false
  @State private var photoItem: PhotosPickerItem?
  @State private var send: AppModel.SendRequest?
  @State private var sendId: String?
  @State private var work: Task<Void, Never>?

  init(rental: RentalView, phase: Phase, part: Part, angle: ReturnWitnessLogic.View, old: PartObservation?, out: PartObservation?,
       typing: Bool, advance: @escaping () -> Void) {
    self.rental = rental
    self.phase = phase
    self.part = part
    self.angle = angle
    self.old = old
    self.out = out
    self.advance = advance
    let skipped = old.map(rental.skips.isNotCounted) == true
    let saved = skipped ? nil : old
    let initial = saved?.confirmed.count ?? rental.count(for: part.partId, phase: phase) ?? part.qty
    _mode = State(initialValue: typing ? .type : (skipped ? .skip : (old == nil ? nil : .type)))
    _skip = State(initialValue: old.flatMap(rental.skips.revision(for:))?.new ?? "")
    _label = State(initialValue: saved?.confirmed.labelText ?? "")
    _note = State(initialValue: saved?.confirmed.note ?? "")
    _count = State(initialValue: initial)
    _present = State(initialValue: saved?.confirmed.present ?? (initial > 0))
    _proposal = State(initialValue: old?.proposed)
    _proposalSide = State(initialValue: old?.side ?? .typed)
  }

  var body: some SwiftUI.View {
    CardBox {
      VStack(alignment: .leading, spacing: T.gap) {
        HStack(alignment: .firstTextBaseline, spacing: T.gap) {
          Text(part.label).font(T.row).fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 0)
          ViewTag(text: S.t("view.\(angle.rawValue)"))
        }
        if let old {
          let skipped = rental.skips.revision(for: old)?.new.isEmpty == false
          StateChip(text: S.t(skipped ? "capture.skipped" : "capture.confirmed"))
        }
        if phase == .back {
          SectionTitle(S.t("capture.out_picture"))
          if let id = out?.photoLocalId, let data = app.evidence(Evidence.picture(id)) {
            EvidencePicture(data: data, key: "capture.out_picture")
          } else {
            Text(S.t("capture.no_out_picture")).font(T.small)
          }
        }
        // The picture sits in a foam slot; with no picture yet the slot shows the foam stripes.
        FoamSlot(padding: T.space.none) {
          if let data = photo?.data ?? old?.photoLocalId.flatMap({ app.evidence(Evidence.picture($0)) }) {
            EvidencePicture(data: data, key: "capture.camera")
          } else {
            FoamStripes().frame(height: T.size.photoPreview)
          }
        }
        RentalButtonRow {
          RentalButton(key: "capture.camera", icon: T.icon.camera) {
            if UIImagePickerController.isSourceTypeAvailable(.camera) { camera = true }
            else { picking = true }
          }
          RentalButton(key: "capture.type", icon: T.icon.type, action: typeNote)
            .accessibilityAddTraits(mode == .type ? .isSelected : [])
          LinkWordButton(key: "capture.skip") {
            mode = .skip
            message = nil
            notices = []
          }
            .accessibilityAddTraits(mode == .skip ? .isSelected : [])
        }
        .disabled(busy)
        if app.pictureReadUnavailable(label: part.label) {
          ReadModelCard(busy: busy, onType: typeNote)
        }
        if busy { ReadingMark(word: app.readingStatus(sendId: sendId)) }
        if let message { ErrorLine(text: S.t(message)) }
        ReadNotices(notices: notices)
        if let mode {
          if mode == .skip {
            RentalField(key: "capture.skip_reason", text: $skip, limit: app.returnRules[.confirmedNoteMax] -
                        S.t("capture.skipped").unicodeScalars.count - 2, multiline: true)
          } else {
            fields
          }
          // Outlined: the screen's one filled button is the pinned next step.
          RentalButton(key: "capture.confirm") { save() }
            .disabled(busy || (mode == .skip ? clean(skip).isEmpty : marks.contains { $0.picked && $0.partId.isEmpty }))
        }
      }
    }
    .foregroundStyle(T.p.text)
    .photosPicker(isPresented: $picking, selection: $photoItem, matching: .images)
    .onChange(of: photoItem) { _, item in
      guard let item else { return }
      work = Task {
        if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data), !Task.isCancelled {
          await read(image)
        } else if !Task.isCancelled {
          typeNote()
        }
        photoItem = nil
      }
    }
    .fullScreenCover(isPresented: $camera) {
      RentalCamera { image in
        camera = false
        if let image { work = Task { await read(image) } }
      }
      .ignoresSafeArea()
    }
    .sheet(item: $send) { request in
      SendSheet(request: request, onSend: {
        send = nil
        busy = true
        sendId = request.id.uuidString.lowercased()
        work = Task {
          acceptPicture(await app.readPictureInCloud(request))
          sendId = nil
          busy = false
        }
      }, onNotNow: {
        send = nil
      })
    }
    .onDisappear { work?.cancel() }
  }

  @ViewBuilder private var fields: some SwiftUI.View {
    if let proposal {
      Text(S.t("capture.proposal_waiting")).font(T.body)
      if !proposal.object.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        Text("\(S.t("capture.object")) \(plainAnswer(proposal.object))").font(T.bodyBold)
      }
    } else {
      Text(S.t("capture.typed_path")).font(T.body)
    }
    if let source { SourceChip(side: source) }
    RentalField(key: "capture.label_text", text: $label, limit: app.returnRules[.confirmedLabelMax])
    RentalField(key: "capture.note", text: $note, limit: app.returnRules[.confirmedNoteMax], multiline: true)
      .onChange(of: note) { _, _ in
        notices = []
        marks = marks.filter { $0.fromPicture || note.range(of: $0.text, options: .literal) != nil }
      }
    RentalButton(key: "up.feature_f2_note_marks") { work = Task { await readMarks() } }
      .disabled(busy || clean(note).isEmpty)
    if app.gateState != .ready, !clean(note).isEmpty, !app.pictureReadUnavailable(label: part.label) {
      ReadModelCard(busy: busy, onType: typeNote)
    }
    ForEach(marks.indices, id: \.self) { i in
      Toggle(isOn: $marks[i].picked) {
        Text("\(S.t("mark.kind.\(marks[i].kind.rawValue)")) \(marks[i].text)").font(T.body)
      }
      if marks[i].picked && marks[i].partId.isEmpty {
        FieldBox(label: S.t("reason.needs_pick")) {
          Picker(S.t("reason.needs_pick"), selection: $marks[i].partId) {
            Text(S.t("rental.kit")).tag("")
            ForEach(rental.kit.parts, id: \.partId) { Text($0.label).tag($0.partId) }
          }
          .pickerStyle(.menu)
        }
      }
    }
    RentalField(key: "capture.marks", text: $typedMark, limit: app.markTextLimit)
    ChoiceRow(label: S.t("capture.object"), options: [(true, S.t("capture.present")), (false, S.t("capture.absent"))],
              selection: Binding(get: { present }, set: { value in
      present = value == true
      if present && count == 0 { count = max(part.qty, 1) }
    }))
    if present {
      ChoiceRow(label: S.t("capture.count"), options: (0...min(part.qty, 5)).map { ($0, String($0)) },
                selection: Binding(get: { count }, set: { value in
        if let value { count = value; present = value > 0 }
      }))
      if part.qty > 5 {
        Stepper(value: $count, in: app.returnRules[.confirmedCountMin]...app.returnRules[.confirmedCountMax]) {
          Text("\(S.t("capture.count")) \(count)").font(T.body)
        }
        .onChange(of: count) { _, value in if value == 0 { present = false } }
      }
    }
  }

  private func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

  private func save() {
    let reason = mode == .skip ? clean(skip) : nil
    let confirmed: ConfirmedObservation
    if let reason {
      let prior = rental.observations.last { $0.partId == part.partId && $0.phase == phase }?.confirmed.count ?? 0
      confirmed = ConfirmedObservation(labelText: "", note: "\(S.t("capture.skipped")): \(reason)", present: prior > 0, count: prior)
    } else {
      confirmed = ConfirmedObservation(labelText: clean(label), note: clean(note), present: present, count: present ? count : 0)
    }
    var drafts = marks.filter(\.picked).map { MarkDraft(partId: $0.partId, text: $0.text, kind: $0.kind) }
    if !clean(typedMark).isEmpty { drafts.append(MarkDraft(partId: part.partId, text: clean(typedMark), kind: .other)) }
    let draft = CaptureDraft(confirmed: confirmed, proposal: proposal, side: proposalSide, photo: photo, marks: drafts, skipReason: reason)
    if app.saveCapture(rental.rental.id, phase: phase, part: part.partId, view: angle, draft: draft) != nil { advance() }
    else { message = "err.save" }
  }

  private func typeNote() {
    mode = .type
    message = nil
    notices = []
  }

  private func read(_ image: UIImage) async {
    guard let file = RentalCamera.photo(image) else { typeNote(); return }
    photo = file
    mode = .picture
    message = nil
    notices = []
    let replacingLabel = label == proposal?.labelText
    proposal = nil
    proposalSide = .typed
    marks = []
    source = nil
    busy = true
    defer { busy = false }
    let (answer, attempted) = await app.readPicture(file, label: part.label)
    guard !Task.isCancelled else { return }
    if let answer { acceptPicture(answer, replacingLabel: replacingLabel) }
    else if app.online, let request = app.pictureRequest(file, label: part.label) { send = request }
    else if attempted { message = "reason.picture_refused" }
  }

  private func acceptPicture(_ answer: RentalAnswer?, replacingLabel: Bool = false) {
    guard !Task.isCancelled else { return }
    guard let answer else {
      message = "reason.picture_refused"
      return
    }
    notices = answer.notices
    let value = try? answer.value["proposal"]?.decode(PictureProposal.self)
    proposal = value
    proposalSide = value == nil ? .typed : answer.side
    if let text = value?.labelText, !answer.blankLabel { label = text }
    else if answer.blankLabel && replacingLabel { label = "" }
    marks = (value?.marks ?? []).map {
      Suggested(partId: part.partId, text: $0.text, kind: $0.kind, fromPicture: true)
    }
    source = value == nil ? nil : answer.chip
  }

  private func readMarks() async {
    busy = true
    message = nil
    notices = []
    defer { busy = false }
    let original = note
    let answer = await app.readNoteMarks(original, labels: rental.kit.parts.map(\.label), onScreenLabel: part.label)
    guard !Task.isCancelled, note == original else { return }
    guard let answer, let found = answer.value["marks"]?.array else {
      if app.gateState == .ready { message = "reason.note_refused" }
      return
    }
    notices = answer.notices
    if !notices.isEmpty { source = answer.chip }
    if found.isEmpty {
      marks.removeAll { !$0.fromPicture }
      return
    }
    marks = found.compactMap { item in
      guard let text = item["text"]?.text, let raw = item["kind"]?.text, let kind = MarkKind(rawValue: raw) else { return nil }
      let label = item["part_label"]?.text
      let parts = label?.utf8.elementsEqual(part.label.utf8) == true ? [part] : rental.kit.parts.filter { $0.label == label }
      let partId = parts.count == 1 && item["needs_pick"] == .bool(false) ? parts[0].partId : ""
      return Suggested(partId: partId, text: text, kind: kind)
    }
    source = answer.chip
  }
}
