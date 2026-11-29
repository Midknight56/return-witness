import Foundation
import HybridKit
import ReturnWitnessLogic
import Synchronization

extension AppModel {
  private struct PacketInputs: Equatable, Sendable {
    let facts: LogicJSON
    let slots: [String: String]
    let skippedLines: [String]
  }

  private func packetInputs(_ view: RentalView) -> PacketInputs? {
    guard let counts = try? LogicJSON(encoding: view.counts.counts),
          let missing = try? LogicJSON(encoding: view.counts.missing) else { return nil }
    let marks = view.marks.map { mark in
      LogicJSON.object(["text": .string(mark.text), "status": .string(mark.status.rawValue)])
    }
    let facts = LogicJSON.object(["counts": counts, "missing": missing, "marks": .array(marks)])
    let shop = settings?.shopName ?? workspace?.name ?? ""
    let slots = ["SHOP": shop, "DATE": Dates.saved(view.rental.backAt ?? view.rental.outAt)]
    return PacketInputs(facts: facts, slots: slots, skippedLines: view.skippedLines)
  }

  func packetSummary(_ view: RentalView, draft: String? = nil, closing: String = "") -> String {
    guard let input = packetInputs(view) else { return "" }
    let typed = closing.trimmingCharacters(in: .whitespacesAndNewlines)
    let answer = typed.isEmpty ? draft.map { LogicJSON.object(["body": .string($0)]) } ?? .null : .null
    guard let summary = try? rentalAI.checks.checkF5(
      answer, facts: input.facts, slots: input.slots, words: S.table.table, skippedLines: input.skippedLines
    ).body else { return "" }
    return typed.isEmpty ? summary : summary + "\n" + typed
  }

  var packetReadUnavailable: Bool {
    gateState != .ready && (!online || packetRequest() == nil)
  }

  func packetRequest() -> SendRequest? {
    rentalSend(.packet, text: rentalAI.prompt(.packet, cloud: true))
  }

  func writePacket(
    _ view: RentalView, approved request: SendRequest? = nil
  ) async -> (answer: RentalAnswer?, reason: PacketResult.Refusal?) {
    guard let inputs = packetInputs(view) else { return (nil, .schema) }
    let checks = rentalAI.checks
    let words = S.table.table
    let refusal = Mutex<PacketResult.Refusal>(.schema)
    let check: @Sendable (LogicJSON) -> LogicJSON? = { answer in
      let raw = closingWithFullStop(answer)
      guard let result = try? checks.checkF5(raw, facts: inputs.facts, slots: inputs.slots, words: words,
                                            skippedLines: inputs.skippedLines) else { return nil }
      if let reason = result.reason {
        refusal.withLock { $0 = reason }
        return nil
      }
      return raw
    }

    let text = rentalAI.prompt(.packet, cloud: request != nil)
    let answer: RentalAnswer?
    if let request {
      guard request.feature == RentalFeature.packet.rawValue, request.text == text, request.files.isEmpty,
            loggedSend(request) else { return (nil, .schema) }
      let spec = featureSpec(.packet, mode: .onlyInCloud, models: config.modelList(ModelLists.heavyKey))
      answer = try? await readInCloud(spec, text: text, sendId: request.id.uuidString.lowercased(), check: check)
    } else {
      let spec = featureSpec(.packet, mode: .onlyOnDevice)
      answer = await readOnDevice(spec, text: text, generating: PacketAnswer.self, check: check)
      if answer == nil && gateState != .ready { return (nil, nil) }
    }
    guard rentalView(view.rental.id).flatMap(packetInputs) == inputs else { return (nil, .schema) }
    return (answer, answer == nil ? refusal.withLock { $0 } : nil)
  }
}

/// Greedy device reads write the closing with no full stop ("Thank you for renting with us"). Add the one full stop the
/// closing rule needs after a last letter; every word is still checked against the closing word list.
nonisolated private func closingWithFullStop(_ answer: LogicJSON) -> LogicJSON {
  guard var fields = answer.object, let body = answer["body"]?.text else { return answer }
  let line = body.trimmingCharacters(in: .whitespacesAndNewlines)
  guard let last = line.unicodeScalars.last, CharacterSet.letters.contains(last) else { return answer }
  fields["body"] = .string(line + ".")
  return .object(fields)
}
