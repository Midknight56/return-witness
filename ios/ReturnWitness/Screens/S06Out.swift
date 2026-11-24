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
    let position = index ?? slots.firstIndex(where: { $0.old == nil }) ?? slots.count
    ScreenFrame(title: S.t(title), titleID: title) {
      HStack(spacing: T.gap) {
        RentalButton(key: "home.title") { nav.rental = .desk }
        if inPhase {
          RentalButton(key: phase == .out ? "sign.out" : "sign.back") { nav.rental = .sign(id) }
        } else {
          RentalButton(key: "rental.open") { nav.rental = view.rental.route }
        }
      }
      if inPhase {
        if phase == .out {
          RentalButton(key: "capture.back_title", id: "capture.start_return") {
            if app.startReturn(id) { nav.rental = .back(id) } else { failed = true }
          }
        } else {
          RentalButton(key: "pair.title", id: "capture.pairs") { nav.rental = .pair(id) }
        }
        if failed { ErrorLine(text: S.t("err.save")) }
        if slots.indices.contains(position) {
          let slot = slots[position]
          CaptureSlot(rental: view, phase: phase, part: slot.part, angle: slot.angle, old: slot.old, out: slot.out) {
            if position + 1 < slots.count { index = position + 1 }
            else { nav.rental = phase == .out ? .sign(id) : .pair(id) }
          }
          .id(position)
        }
        HStack(spacing: T.gap) {
          RentalButton(key: "pair.previous") { index = min(position - 1, slots.count - 1) }.disabled(position <= 0)
          if slots.indices.contains(position) {
            RentalButton(key: "pair.next") { index = position + 1 }.disabled(position + 1 >= slots.count)
          }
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
  @State private var busy = false
  @State private var picking = false
  @State private var camera = false
  @State private var photoItem: PhotosPickerItem?
  @State private var send: AppModel.SendRequest?
  @State private var work: Task<Void, Never>?

  init(rental: RentalView, phase: Phase, part: Part, angle: ReturnWitnessLogic.View, old: PartObservation?, out: PartObservation?,
       advance: @escaping () -> Void) {
    self.rental = rental
    self.phase = phase
    self.part = part
    self.angle = angle
    self.old = old
    self.out = out
    self.advance = advance
    let counted = rental.observations.contains { $0.partId == part.partId && $0.phase == phase }
    let initial = old?.confirmed.count ?? (counted ? rental.count(for: part.partId, phase: phase) : part.qty)
    _mode = State(initialValue: old == nil ? nil : .type)
    _label = State(initialValue: old?.confirmed.labelText ?? "")
    _note = State(initialValue: old?.confirmed.note ?? "")
    _count = State(initialValue: initial)
    _present = State(initialValue: old?.confirmed.present ?? (initial > 0))
    _proposal = State(initialValue: old?.proposed)
    _proposalSide = State(initialValue: old?.side ?? .typed)
  }

  var body: some SwiftUI.View {
    CardBox(raised: true) {
      VStack(alignment: .leading, spacing: T.gap) {
        Text(part.label).font(T.bodyBold)
        Text(S.t("view.\(angle.rawValue)")).font(T.small)
        if old != nil { ChipView(text: S.t("capture.confirmed")) }
        if phase == .back {
          SectionTitle(S.t("capture.out_picture"))
          if let id = out?.photoLocalId, let data = app.evidence(Evidence.picture(id)) {
            EvidencePicture(data: data, key: "capture.out_picture")
          } else {
            Text(S.t("capture.no_out_picture")).font(T.small)
          }
        }
        EvidencePicture(data: photo?.data ?? old?.photoLocalId.flatMap { app.evidence(Evidence.picture($0)) }, key: "capture.camera")
        HStack(spacing: T.space.snug) {
          RentalButton(key: "capture.camera") {
            if UIImagePickerController.isSourceTypeAvailable(.camera) { camera = true }
            else { picking = true }
          }
          RentalButton(key: "capture.type") { mode = .type; message = nil }
            .accessibilityAddTraits(mode == .type ? .isSelected : [])
          RentalButton(key: "capture.skip") { mode = .skip; message = nil }
            .accessibilityAddTraits(mode == .skip ? .isSelected : [])
        }
        .disabled(busy)
        if busy { ReadingMark() }
        if let message { ErrorLine(text: S.t(message)) }
        if let mode {
          if mode == .skip {
            RentalField(key: "capture.skip_reason", text: $skip, limit: app.returnRules[.confirmedNoteMax] -
                        S.t("capture.skipped").unicodeScalars.count - 2, multiline: true)
          } else {
            fields
          }
          RentalButton(key: "capture.confirm", main: true) { save() }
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
          message = "reason.picture_refused"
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
        work = Task {
          acceptPicture(await app.readPictureInCloud(request))
          busy = false
        }
      }, onNotNow: {
        send = nil
        message = "reason.picture_refused"
      })
    }
    .onDisappear { work?.cancel() }
  }

  @ViewBuilder private var fields: some SwiftUI.View {
    if let proposal {
      Text(S.t("capture.proposal_waiting")).font(T.body)
      Text("\(S.t("capture.object")) \(proposal.object)").font(T.bodyBold)
    } else {
      Text(S.t("capture.typed_path")).font(T.body)
    }
    if let source { SourceChip(side: source) }
    RentalField(key: "capture.label_text", text: $label, limit: app.returnRules[.confirmedLabelMax])
    RentalField(key: "capture.note", text: $note, limit: app.returnRules[.confirmedNoteMax], multiline: true)
      .onChange(of: note) { _, _ in
        marks = marks.filter { $0.fromPicture || note.range(of: $0.text, options: .literal) != nil }
      }
    RentalButton(key: "up.feature_f2_note_marks") { work = Task { await readMarks() } }
      .disabled(busy || clean(note).isEmpty)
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
    let skipped = mode == .skip
    let prior = rental.count(for: part.partId, phase: phase)
    let confirmed = skipped
      ? ConfirmedObservation(labelText: "", note: "\(S.t("capture.skipped")): \(clean(skip))", present: prior > 0, count: prior)
      : ConfirmedObservation(labelText: clean(label), note: clean(note), present: present, count: present ? count : 0)
    var drafts = marks.filter(\.picked).map { MarkDraft(partId: $0.partId, text: $0.text, kind: $0.kind) }
    if !clean(typedMark).isEmpty { drafts.append(MarkDraft(partId: part.partId, text: clean(typedMark), kind: .other)) }
    let draft = CaptureDraft(confirmed: confirmed, proposal: proposal, side: proposalSide, photo: photo, marks: drafts, skipped: skipped)
    if app.saveCapture(rental.rental.id, phase: phase, part: part.partId, view: angle, draft: draft) != nil { advance() }
    else { message = "err.save" }
  }

  private func read(_ image: UIImage) async {
    guard let file = RentalCamera.photo(image) else { message = "reason.picture_refused"; return }
    photo = file
    mode = .picture
    message = nil
    proposal = nil
    proposalSide = .typed
    marks = []
    source = nil
    busy = true
    defer { busy = false }
    let answer = await app.readPicture(file, label: part.label)
    guard !Task.isCancelled else { return }
    if let answer { acceptPicture(answer) }
    else if app.online, let request = app.pictureRequest(file, label: part.label) { send = request }
    else { message = "reason.picture_refused" }
  }

  private func acceptPicture(_ answer: RentalAnswer?) {
    guard !Task.isCancelled else { return }
    guard let answer, let value = try? answer.value["proposal"]?.decode(PictureProposal.self) else {
      message = "reason.picture_refused"
      return
    }
    proposal = value
    proposalSide = answer.side
    label = value.labelText
    marks = value.marks.map { Suggested(partId: part.partId, text: $0.text, kind: $0.kind, fromPicture: true) }
    source = answer.chip
  }

  private func readMarks() async {
    busy = true
    message = nil
    defer { busy = false }
    let original = note
    let answer = await app.readNoteMarks(original, labels: rental.kit.parts.map(\.label))
    guard !Task.isCancelled, note == original else { return }
    guard let answer, let found = answer.value["marks"]?.array, !found.isEmpty else {
      message = "reason.note_refused"
      return
    }
    marks = found.compactMap { item in
      guard let text = item["text"]?.text, let raw = item["kind"]?.text, let kind = MarkKind(rawValue: raw) else { return nil }
      let parts = rental.kit.parts.filter { $0.label == item["part_label"]?.text }
      let partId = parts.count == 1 && item["needs_pick"] == .bool(false) ? parts[0].partId : ""
      return Suggested(partId: partId, text: text, kind: kind)
    }
    source = answer.chip
  }
}
