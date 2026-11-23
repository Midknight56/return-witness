public struct CloseResult: Codable, Equatable, Sendable {
  public let ok: Bool
  public let reason: Reason

  public enum Reason: String, Codable, Sendable {
    case signed
    case reasonProvided = "reason_provided"
    case signaturesOrReasonRequired = "signatures_or_reason_required"
  }
}

public func closeGuard(_ signed: Signed, closeReason: String?, rules: ReturnRules) -> CloseResult {
  if [signed.outStaff, signed.outRenter, signed.backStaff, signed.backRenter]
    .allSatisfy({ $0?.isEmpty == false }) {
    return CloseResult(ok: true, reason: .signed)
  }
  if let closeReason, !LogicText.isBlank(closeReason),
     (rules[.closeReasonMin]...rules[.closeReasonMax]).contains(closeReason.unicodeScalars.count) {
    return CloseResult(ok: true, reason: .reasonProvided)
  }
  return CloseResult(ok: false, reason: .signaturesOrReasonRequired)
}
