import Foundation
import HybridKit
import ReturnWitnessLogic
import Synchronization

extension AppModel {
  private func packetInputs(_ view: RentalView) -> (facts: LogicJSON, slots: [String: String])? {
    guard let counts = try? LogicJSON(encoding: view.counts.counts),
          let missing = try? LogicJSON(encoding: view.counts.missing) else { return nil }
    // The model body projects only counts, missing items, and mark text and status.
    let parts = view.kit.parts.map { LogicJSON.string($0.label) }
    let marks = view.marks.map { mark in
      var fields: [String: LogicJSON] = ["text": .string(mark.text), "status": .string(mark.status.rawValue)]
      if let part = view.kit.parts.first(where: { $0.partId == mark.partId }) {
        fields["part"] = .string(part.label)
      }
      return LogicJSON.object(fields)
    }
    let facts = LogicJSON.object(["counts": counts, "missing": missing, "marks": .array(marks), "parts": .array(parts)])
    let shop = settings?.shopName ?? workspace?.name ?? ""
    return (facts, ["SHOP": shop, "DATE": Dates.saved(view.rental.backAt ?? view.rental.outAt)])
  }

  func packetSummary(_ view: RentalView, draft: String? = nil) -> String {
    guard let input = packetInputs(view) else { return "" }
    let body = draft.map { plainAnswer($0.replacingOccurrences(of: "**", with: "")) } ?? (try? rentalAI.checks.checkF5(.null, facts: input.facts, slots: input.slots, words: S.table.table))?.body ?? ""
    return ([body] + view.skippedLines).joined(separator: "\n")
  }

  private func packetText(_ facts: LogicJSON, cloud: Bool = false) -> String? {
    guard let body = try? ReturnWitnessLogic.cloudBody(.f5, facts), let text = try? body.jsonText(),
          !personalHit(text, denyList: renterValues) else { return nil }
    return rentalAI.prompt(.packet, values: ["facts": text], cloud: cloud)
  }

  func packetRequest(_ view: RentalView) -> SendRequest? {
    guard let inputs = packetInputs(view), let text = packetText(inputs.facts, cloud: true) else { return nil }
    return rentalSend(.packet, text: text)
  }

  func writePacket(
    _ view: RentalView, approved request: SendRequest? = nil
  ) async -> (answer: RentalAnswer?, reason: PacketResult.Refusal?) {
    guard let inputs = packetInputs(view), let text = packetText(inputs.facts, cloud: request != nil) else {
      return (nil, nil)
    }
    let checks = rentalAI.checks
    let words = S.table.table
    let refusal = Mutex<PacketResult.Refusal?>(nil)
    let check: @Sendable (LogicJSON) -> LogicJSON? = { raw in
      guard let result = try? checks.checkF5(raw, facts: inputs.facts, slots: inputs.slots, words: words) else {
        return nil
      }
      if let reason = result.reason {
        refusal.withLock { $0 = reason }
        return nil
      }
      return .object(["body": .string(result.body)])
    }

    let answer: RentalAnswer?
    if let request {
      guard request.feature == RentalFeature.packet.rawValue, request.text == text, request.files.isEmpty,
            loggedSend(request) else { return (nil, nil) }
      let spec = featureSpec(.packet, models: config.modelList(ModelLists.heavyKey))
      answer = try? await readInCloud(spec, text: text, sendId: request.id.uuidString.lowercased(), check: check)
    } else {
      let spec = featureSpec(.packet, mode: .onlyOnDevice)
      answer = await readOnDevice(spec, text: text, generating: PacketAnswer.self, check: check)
    }
    guard let current = rentalView(view.rental.id).flatMap(packetInputs),
          current.facts == inputs.facts, current.slots == inputs.slots else { return (nil, nil) }
    return (answer, answer == nil ? refusal.withLock { $0 } : nil)
  }
}
