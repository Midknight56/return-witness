import Foundation
import HybridKit
import ReturnWitnessLogic

extension AppModel {
  private func packetInputs(_ view: RentalView) -> (facts: LogicJSON, slots: [String: String])? {
    guard let counts = try? LogicJSON(encoding: view.counts.counts),
          let missing = try? LogicJSON(encoding: view.counts.missing) else { return nil }
    let marks = view.marks.map { mark in
      LogicJSON.object(["text": .string(mark.text), "status": .string(mark.status.rawValue)])
    }
    let facts = LogicJSON.object(["counts": counts, "missing": missing, "marks": .array(marks)])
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

  func writePacket(_ view: RentalView, approved request: SendRequest? = nil) async -> RentalAnswer? {
    guard let inputs = packetInputs(view), let text = packetText(inputs.facts, cloud: request != nil) else { return nil }
    let checks = rentalAI.checks
    let words = S.table.table
    let check: @Sendable (LogicJSON) -> LogicJSON? = { raw in
      guard let result = try? checks.checkF5(raw, facts: inputs.facts, slots: inputs.slots, words: words),
            result.source == .model else { return nil }
      return .object(["body": .string(result.body)])
    }

    let answer: RentalAnswer?
    if let request {
      guard request.feature == RentalFeature.packet.rawValue, request.text == text, request.files.isEmpty,
            loggedSend(request) else { return nil }
      let spec = featureSpec(.packet, models: config.modelList(ModelLists.heavyKey))
      answer = try? await readInCloud(spec, text: text, sendId: request.id.uuidString.lowercased(), check: check)
    } else {
      let spec = featureSpec(.packet, mode: .onlyOnDevice)
      answer = await readOnDevice(spec, text: text, generating: PacketAnswer.self, check: check)
    }
    guard let current = rentalView(view.rental.id).flatMap(packetInputs),
          current.facts == inputs.facts, current.slots == inputs.slots else { return nil }
    return answer
  }
}
