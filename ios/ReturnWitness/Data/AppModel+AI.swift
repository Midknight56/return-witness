import HybridKit

extension AppModel {
  func featureWords(_ id: String) -> String {
    if id == AIService.probe { return S.t("ledger.probe") }
    if id == RentalFeature.packet.rawValue { return S.t("up.feature_packet_closing") }
    if RentalFeature(rawValue: id) != nil { return S.t("up.feature_\(id)") }
    return S.t("up.feature")
  }

  static func side(_ source: AnswerSource?, reported: Bool) -> SourceChip.Side? {
    guard reported else { return .unknown }
    switch source {
    case .onDevice: return .device
    case .inCloud: return .cloud
    default: return nil
    }
  }

  func refreshLedger() async {
    var waiting: [String: Int] = [:]
    for job in jobs where job.isLive { waiting[job.feature, default: 0] += 1 }
    var counts = await ai.ledger.counts(waiting: waiting)
    var sent = await ai.ledger.bytesUp()
    for entry in await ai.ledger.store.entries() where entry.source == .inCloud {
      let reported = AnswerSource.isReported(modelVersion: entry.modelName)
      let unreported = entry.ok && !reported
      let appRejected = !entry.ok && entry.failure == .badOutput && reported
      if (unreported || appRejected), let count = counts[entry.feature], count.cloud > 0 {
        counts[entry.feature]?.cloud -= 1
      }
      if unreported { sent -= entry.bytesUp }
    }
    ledgerCounts = counts
    bytesUp = max(0, sent)
  }
}
