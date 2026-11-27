import Foundation
import HybridKit
import ReturnWitnessLogic

extension AppModel {
  func saveCapture(
    _ id: String, phase: Phase, part partId: String, view angle: ReturnWitnessLogic.View, draft: CaptureDraft
  ) -> PartObservation? {
    guard rentalWritesOpen, let view = rentalView(id), view.rental.state.rawValue == phase.rawValue,
          let part = view.kit.parts.first(where: { $0.partId == partId }), part.views.contains(angle),
          draft.skipReason?.isEmpty != true,
          (try? validateConfirmedCount(draft.confirmed, rules: returnRules)) != nil else { return nil }

    let pair = view.pairs.first { $0.partId == partId && $0.view == angle }
    let previous = phase == .out ? pair?.out : pair?.back
    let priorSkip = previous.flatMap(view.skips.revision(for:))
    let skipped = draft.skipReason != nil
    let last = view.observations.last.flatMap { Dates.instant($0.at) } ?? .distantPast
    let lastSkip = priorSkip.flatMap { Dates.instant($0.at) } ?? .distantPast
    let at = Dates.stamp(max(.now, max(last, lastSkip).addingTimeInterval(0.001)))
    var observation = previous ?? PartObservation(id: Dates.newId(), rentalId: id, phase: phase, partId: partId, view: angle,
                                              confirmed: draft.confirmed, side: .typed, at: at,
                                              createdAt: at, updatedAt: at, revision: 1)
    var revisions: [Revision] = []
    var versions: [PartObservation] = []
    if let previous {
      let confirmed = draft.confirmed
      let presence: [ConfirmedEdit] = [.present(confirmed.present), .count(confirmed.count)]
      let edits = (confirmed.present ? presence : Array(presence.reversed())) + [.labelText(confirmed.labelText), .note(confirmed.note)]
      do {
        for edit in edits {
          let number = observation.revision
          (observation, revisions) = try editConfirmedField(observation, history: revisions, edit: edit,
                                                           id: Dates.newId(), at: at, rules: returnRules)
          if observation.revision != number { versions.append(observation) }
        }
      } catch { return nil }
      if revisions.isEmpty {
        guard previous.revision < returnRules[.observationRevisionMax] else { return nil }
        observation.revision += 1
      }
    }

    var rows: [Row] = []
    var remove: [(kind: String, id: String)] = []
    if let photo = draft.photo, !skipped {
      guard let image = Evidence(photo) else { return nil }
      let photoId = Dates.newId()
      rows.append(("blobs", Evidence.picture(photoId), image))
      if let old = observation.photoLocalId,
         !view.observations.contains(where: { $0.id != observation.id && $0.photoLocalId == old }) {
        remove.append(("blobs", Evidence.picture(old)))
      }
      observation.photoLocalId = photoId
    }
    observation.proposed = skipped ? nil : draft.proposal
    observation.side = observation.proposed == nil ? .typed : draft.side
    observation.model = nil
    observation.at = at
    observation.updatedAt = at
    let kind = "rentals/\(id)/observations"
    rows.append((kind, observation.id, observation))
    let oldReason = priorSkip?.new ?? ""
    if skipped || !oldReason.isEmpty {
      revisions.append(Revision(id: Dates.newId(), rentalId: id, target: observation.id, field: "skipped",
                                old: oldReason, new: draft.skipReason ?? "", by: .staff, at: at))
    }
    rows += revisions.map { ("rentals/\(id)/revisions", $0.id, $0) }
    if !skipped {
      rows += markRows(draft.marks.map { (observation, $0) }, in: view, at: at)
    }

    // The phone writes once. Sync still needs every step of the observation's revision.
    let preceding: [(kind: String, id: String, value: JSONValue)]
    do {
      preceding = try versions.dropLast().map { version in
        var row = observation
        row.confirmed = version.confirmed
        row.revision = version.revision
        return (kind, row.id, try JSONValue(data: JSONEncoder().encode(row)))
      }
    } catch { return nil }
    guard commit(rows, remove: remove, preceding: preceding) else { return nil }
    log("capture", [
      "phase": .word(phase.rawValue), "source": .word(observation.photoLocalId == nil ? "typed" : "photo"),
      "outcome": .word(skipped ? "skipped" : "confirmed"),
    ])
    return observation
  }

  func foundLate(_ id: String, part partId: String, note: String) -> Bool {
    let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !note.isEmpty, let view = rentalView(id), view.rental.state == .back,
          view.counts.missing.contains(where: { $0.partId == partId }),
          let angle = view.kit.parts.first(where: { $0.partId == partId })?.views.first else { return false }
    let old = view.pairs.first { $0.partId == partId && $0.view == angle }?.back
    let confirmed = ConfirmedObservation(labelText: old?.confirmed.labelText ?? "", note: note, present: true,
                                         count: (view.count(for: partId, phase: .back) ?? 0) + 1)
    let draft = CaptureDraft(confirmed: confirmed, proposal: old?.proposed)
    return saveCapture(id, phase: .back, part: partId, view: angle, draft: draft) != nil
  }

  func saveComparedMarks(_ id: String, changes: [(PartObservation, MarkDraft)], appliedJob: String? = nil) -> Bool {
    guard rentalWritesOpen, let view = rentalView(id), view.rental.state == .back else { return false }
    let back = view.countedPairs.compactMap(\.back)
    let current = changes.filter { observation, draft in
      back.contains(observation) && observation.confirmed.note.range(of: draft.text, options: .literal) != nil
    }
    guard current.count == changes.count else { return false }
    var rows = markRows(current, in: view, at: Dates.stamp())
    if let appliedJob {
      let addedMarks = rows.count
      rows.append(("applied_job", appliedJob, AppliedJob(id: appliedJob, addedMarks: addedMarks)))
    }
    return rows.isEmpty || commit(rows)
  }

  private func markRows(_ drafts: [(PartObservation, MarkDraft)], in view: RentalView, at: String) -> [Row] {
    var existing = view.marks
    var rows: [Row] = []
    for (observation, draft) in drafts {
      guard !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            draft.text.unicodeScalars.count <= markTextLimit,
            view.kit.parts.contains(where: { $0.partId == draft.partId }),
            !existing.contains(where: {
              $0.partId == draft.partId && $0.text.utf8.elementsEqual(draft.text.utf8) && $0.quoteFrom == observation.id
            }) else { continue }
      let mark = createMark(Mark(id: Dates.newId(), rentalId: observation.rentalId, partId: draft.partId, text: draft.text,
                                 kind: draft.kind, firstSeen: observation.phase, quoteFrom: observation.id,
                                 createdAt: at, updatedAt: at, revision: 1))
      rows.append(("rentals/\(observation.rentalId)/marks", mark.id, mark))
      existing.append(mark)
    }
    return rows
  }

  func reviewMark(_ mark: Mark, status: MarkStatus) -> Bool {
    guard rentalWritesOpen, let view = rentalView(mark.rentalId), view.rental.state == .back,
          mark.firstSeen == .back, view.marks.contains(mark),
          var changed = try? setMarkStatus(mark, status: status, actor: "person") else { return false }
    if mark.status == status { return true }
    changed.revision += 1
    changed.updatedAt = Dates.stamp()
    guard commit([("rentals/\(mark.rentalId)/marks", mark.id, changed)]) else { return false }
    log("mark_set", ["status": .word(status.rawValue)])
    return true
  }
}
