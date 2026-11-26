import HybridKit
import ReturnWitnessLogic
import UIKit

enum RentalPrint {
  static func present(_ html: String) {
    let controller = UIPrintInteractionController.shared
    let info = UIPrintInfo(dictionary: nil)
    info.jobName = S.t("pair.title")
    controller.printInfo = info
    controller.printFormatter = UIMarkupTextPrintFormatter(markupText: html)
    controller.present(animated: true)
  }

  static func pdf(_ html: String, at url: URL) throws {
    let renderer = PacketPageRenderer()
    renderer.addPrintFormatter(UIMarkupTextPrintFormatter(markupText: html), startingAtPageAt: 0)
    let pages = renderer.numberOfPages
    guard pages > 0 else { throw CocoaError(.fileWriteUnknown) }
    renderer.prepare(forDrawingPages: NSRange(location: 0, length: pages))
    try UIGraphicsPDFRenderer(bounds: renderer.paperRect).writePDF(to: url) { context in
      for page in 0..<pages {
        context.beginPage()
        renderer.drawPage(at: page, in: renderer.paperRect)
      }
    }
  }

  static func element(_ tag: String, _ text: String) -> String {
    let escaped = text.replacingOccurrences(of: "&", with: "&amp;")
      .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    return "<\(tag)>\(escaped.replacingOccurrences(of: "\n", with: "<br>"))</\(tag)>"
  }

  static func picture(_ image: Evidence?) -> String {
    guard let image else { return "" }
    return #"<img style="max-width: 100%; max-height: 180px" src="data:\#(image.type);base64,\#(image.base64)">"#  // words-ok: print layout markup
  }

  static func document(_ body: String) -> String {
    #"<html><meta charset="utf-8"><body style="font: 14px sans-serif">\#(body)</body></html>"#  // words-ok: print layout markup
  }
}

nonisolated private final class PacketPageRenderer: UIPrintPageRenderer {
  override var paperRect: CGRect { CGRect(x: 0, y: 0, width: 612, height: 792) }
  override var printableRect: CGRect { paperRect.insetBy(dx: 36, dy: 36) }
}

extension AppModel {
  func packetShareText(_ view: RentalView, draft: String?) -> String {
    let rental = view.rental
    let reason = closeGuard(rental.signed, closeReason: rental.closeReason, rules: returnRules).reason
    var sections = [view.kit.name]
    if let draft { sections.append(plainAnswer(draft).replacingOccurrences(of: "**", with: "")) }
    sections += [packetSummary(view), S.t("reason.\(reason.rawValue)")]
    if let reason = rental.closeReason { sections.append(S.t("packet.close_reason") + ": " + reason) }
    return sections.joined(separator: "\n\n")
  }

  func pairDocument(_ view: RentalView, pairs: [ObservationPair]) -> String {
    RentalPrint.document(RentalPrint.element("h1", S.t("pair.title")) + pairHTML(view, pairs: pairs))
  }

  func packetPDF(_ view: RentalView, draft: String?) -> URL? {
    let title = S.t("packet.title")
    let rental = view.rental
    var body = RentalPrint.element("h1", title) + RentalPrint.element("p", packetShareText(view, draft: draft))
    for phase in Phase.allCases {
      body += RentalPrint.element("h2", S.t("sign.\(phase.rawValue)"))
      for party in SigningParty.allCases {
        body += RentalPrint.element("h3", S.t("sign.\(party.rawValue)"))
        let value = party.stamp(in: rental.signed, phase: phase).map { Dates.saved($0) } ?? S.t("sign.not_signed")
        body += RentalPrint.element("p", value)
        let key = Evidence.signature(rental.id, phase: phase, party: party)
        body += RentalPrint.picture(store.get("blobs", key, as: Evidence.self))
      }
    }
    body += RentalPrint.element("h2", S.t("pair.title")) + pairHTML(view, pairs: view.pairs)
    let folder = exportFolder.appending(path: Dates.newId())
    let url = folder.appending(path: title + ".pdf")
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try RentalPrint.pdf(RentalPrint.document(body), at: url)
      try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
      log("packet_export", ["format": .word("pdf")])
      return url
    } catch { return nil }
  }

  private func pairHTML(_ view: RentalView, pairs: [ObservationPair]) -> String {
    if pairs.isEmpty { return RentalPrint.element("p", S.t("pair.no_pair")) }
    return pairs.map { pair in
      let part = view.kit.parts.first { $0.partId == pair.partId }?.label ?? S.t("capture.object")
      let angle = S.t("view.\(pair.view.rawValue)")
      let heading = RentalPrint.element("h3", part + " " + angle)
      let columns = sideHTML(pair.out, phase: .out, skips: view.skips) + sideHTML(pair.back, phase: .back, skips: view.skips)
      return heading + "<table style='width: 100%; table-layout: fixed'><tr>\(columns)</tr></table>"  // words-ok: print layout markup
    }.joined()
  }

  private func sideHTML(_ row: PartObservation?, phase: Phase, skips: SkipHistory) -> String {
    var cell = RentalPrint.element("h4", S.t("pair.\(phase.rawValue)"))
    if let row, skips.isNotCounted(row) {
      cell += RentalPrint.element("p", S.t("capture.skipped"))
    } else if let row {
      if let photo = row.photoLocalId {
        cell += RentalPrint.picture(store.get("blobs", Evidence.picture(photo), as: Evidence.self))
      }
      cell += RentalPrint.element("p", row.confirmed.labelText)
      cell += RentalPrint.element("p", row.confirmed.note)
      let present = S.t(row.confirmed.present ? "capture.present" : "capture.absent")
      cell += RentalPrint.element("p", "\(present) \(row.confirmed.count)")
    } else {
      cell += RentalPrint.element("p", S.t("pair.no_\(phase.rawValue)"))
    }
    return "<td style='vertical-align: top'>\(cell)</td>"  // words-ok: print layout markup
  }
}
