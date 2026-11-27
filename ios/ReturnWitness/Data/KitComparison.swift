import Foundation
import HybridKit
import ReturnWitnessLogic

private struct KitJobPayload: Codable {
  let rentalId: String
  let sendId: String
  let textSHA: String

  init(rentalId: String, request: AppModel.SendRequest) {
    self.rentalId = rentalId
    sendId = request.id.uuidString.lowercased()
    textSHA = AppModel.sha(request.text)
  }

  init?(_ job: CloudJob) {
    guard let payload = try? JSONDecoder().decode(Self.self, from: Data(job.payload.utf8)) else { return nil }
    self = payload
  }
}

private struct KitComparison {
  let view: RentalView
  let parts: [PartNotes]
  let text: String
}

extension AppModel {
  private func kitComparison(_ id: String) -> KitComparison? {
    guard let view = rentalView(id), view.rental.state == .back else { return nil }
    let pairs = view.countedPairs
    let parts = view.kit.parts.map { part in
      let matches = pairs.filter { $0.partId == part.partId }
      return PartNotes(partId: part.partId, out: notes(matches.compactMap(\.out)), back: notes(matches.compactMap(\.back)))
    }
    guard let encoded = try? LogicJSON(encoding: parts),
          let body = try? ReturnWitnessLogic.cloudBody(.f4, .object(["parts": encoded])),
          let json = try? body["parts"]?.jsonText() else { return nil }
    let text = rentalAI.prompt(.compareKit, values: ["parts": json], cloud: true)
    return KitComparison(view: view, parts: parts, text: text)
  }

  private func notes(_ rows: [PartObservation]) -> [String] {
    rows.map(\.confirmed.note).filter { !$0.isEmpty }
  }

  func kitCompareRequest(_ id: String) -> SendRequest? {
    guard let comparison = kitComparison(id), !kitCompareWaiting(id) else { return nil }
    let preview = zip(comparison.view.kit.parts, comparison.parts).map { part, notes in
      SendRequest.PartPreview(label: part.label, out: notes.out, back: notes.back)
    }
    return rentalSend(.compareKit, text: comparison.text, partPreviews: preview)
  }

  func pairReadUnavailable(_ id: String) -> Bool {
    gateState != .ready && (!online || (!kitCompareWaiting(id) && kitCompareRequest(id) == nil))
  }

  func kitCompareWaiting(_ id: String) -> Bool {
    pendingKitComparison(id) != nil
  }

  func kitCompareCompletion(_ id: String) -> String? {
    let job = jobs.filter { $0.kind == RentalFeature.compareKit.rawValue && $0.target == id && $0.status != .removed }
      .max { $0.createdAt < $1.createdAt }
    guard let job, job.status == .done,
          let count = store.get("applied_job", job.id, as: AppliedJob.self)?.addedMarks else { return nil }
    return S.t("compare.kit_done", ["n": count])
  }

  private func pendingKitComparison(_ id: String) -> CloudJob? {
    jobs.first { $0.kind == "f4_compare_kit" && $0.target == id && $0.isLive }
  }

  func kitCompareCredentialWait(forRental id: String) -> String? {
    pendingKitComparison(id).flatMap { kitCompareCredentialWait(forJob: $0) }
  }

  func kitCompareCredentialWait(forJob job: CloudJob) -> String? {
    guard job.kind == "f4_compare_kit", job.isLive, let payload = KitJobPayload(job) else { return nil }
    return cloudCredentialWaits[payload.sendId]
  }

  func queueKitCompare(_ id: String, request: SendRequest) async -> Bool {
    guard let comparison = kitComparison(id), comparison.text == request.text,
          request.feature == "f4_compare_kit", loggedSend(request), !kitCompareWaiting(id),
          flags.isCloudOn, cloudBlock(text: request.text, personalFields: renterValues) == nil,
          let data = try? JSONEncoder().encode(KitJobPayload(rentalId: id, request: request)),
          kitQueueing.insert(id).inserted else { return false }
    defer { kitQueueing.remove(id) }
    do {
      return try await enqueue(kind: "f4_compare_kit", feature: "f4_compare_kit",
                               payload: String(decoding: data, as: UTF8.self), target: id)
    } catch {
      lastError = String(describing: error)
      return false
    }
  }

  func registerRentalJobs() async {
    await registerJob(kind: "f4_compare_kit") { [weak self] job, model in
      guard let self else { throw HybridError(.cloudOff) }
      return try await self.compareKitJob(job, model: model)
    }
  }

  private func compareKitJob(_ job: CloudJob, model: String) async throws -> String {
    guard job.isApproved, let payload = KitJobPayload(job), let comparison = kitComparison(payload.rentalId),
          Self.sha(comparison.text) == payload.textSHA else { throw HybridError(.badRequest) }
    guard confirm(feature: job.feature, id: payload.sendId, text: comparison.text) else {
      throw HybridError(.badRequest)
    }
    let spec = featureSpec(.compareKit, models: [model])
    let none = LogicJSON.object(["parts": .array([])])
    let answer: RentalAnswer
    do {
      answer = try await readInCloud(spec, text: comparison.text, sendId: payload.sendId) { raw in
        guard self.rentalAI.schemas.isValid(raw, schema: RentalFeature.compareKit.schema) else { return nil }
        return self.rentalAI.checks.checkF4(raw, kit: comparison.parts, fallback: none)
      }
    } catch let error as HybridError where error.kind == .badOutput {
      throw HybridError(.badRequest)
    }
    log("compare", ["kind": .word("kit"), "side": .word(answer.side == .cloud ? "cloud" : "typed")])
    return try answer.value.jsonText()
  }

  func applyKitJob(_ job: CloudJob) {
    guard let payload = KitJobPayload(job), let comparison = kitComparison(payload.rentalId),
          Self.sha(comparison.text) == payload.textSHA, let raw = job.result,
          let parts = (try? LogicJSON(json: raw))?["parts"]?.array else { return }
    let changes = parts.flatMap { part -> [(PartObservation, MarkDraft)] in
      let back = comparison.view.countedPairs.compactMap(\.back).filter { $0.partId == part["part_id"]?.text }
      return Self.comparedChanges(part, observations: back)
    }
    _ = saveComparedMarks(payload.rentalId, changes: changes, appliedJob: job.id)
  }

  func comparePart(_ id: String, pair: ObservationPair) async -> RentalAnswer? {
    guard let view = rentalView(id), let back = pair.back, !view.skips.isNotCounted(back) else { return nil }
    let out = pair.out.flatMap { view.skips.isNotCounted($0) ? nil : $0.confirmed.note } ?? ""
    guard let answer = await comparePartNotes(out: out, back: back.confirmed.note),
          rentalView(id)?.pairs.contains(pair) == true,
          saveComparedMarks(id, changes: Self.comparedChanges(answer.value, observations: [back])) else { return nil }
    log("compare", ["kind": .word("part"), "side": .word(answer.side == .device ? "device" : "typed")])
    return answer
  }

  private static func comparedChanges(_ value: LogicJSON, observations: [PartObservation]) -> [(PartObservation, MarkDraft)] {
    (value["changes"]?.array ?? []).compactMap { change in
      guard let quote = change["quote"]?.text, let kind = change["kind"]?.text.flatMap(MarkKind.init(rawValue:)),
            let row = observations.first(where: { $0.confirmed.note.range(of: quote, options: .literal) != nil }) else { return nil }
      return (row, MarkDraft(partId: row.partId, text: quote, kind: kind))
    }
  }
}

extension AppModel {
  func scheduleKitJobs() {
    kitRetry?.cancel()
    kitRetry = nil
    guard online, flags.isCloudOn, !config.modelList(ModelLists.lightKey).isEmpty,
          let next = jobs.filter({ $0.kind == "f4_compare_kit" && [.waiting, .waitingQuota].contains($0.status) })
            .map(\.nextTryAt).min() else { return }
    kitRetry = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(max(1, next.timeIntervalSinceNow))) } catch { return }
      guard let self else { return }
      self.kitRetry = nil
      await self.runQueue()
    }
  }
}
