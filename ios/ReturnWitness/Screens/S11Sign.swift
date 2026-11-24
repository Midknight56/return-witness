import ReturnWitnessLogic
import SwiftUI
import UIKit

struct SignScreen: SwiftUI.View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  let view: RentalView
  @State private var reason = ""
  @State private var result: String?

  var body: some SwiftUI.View {
    let rental = view.rental
    let id = rental.id
    let phase: Phase = rental.state == .out ? .out : .back
    let stamps = SigningParty.allCases.compactMap { $0.stamp(in: rental.signed, phase: phase) }
    let lead = rental.state == .closed
      ? HeaderLead(key: "packet.title") { nav.rental = .packet(id) }
      : HeaderLead(key: "common.back") { nav.rental = phase == .out ? .out(id) : .marks(id) }
    ScreenFrame(title: S.t("sign.title"), titleID: "sign.title", lead: lead) {
      if rental.state != .closed {
        SectionTitle(S.t(phase == .out ? "sign.out" : "sign.back"))
        Text(S.t(stamps.count == 2 ? "sign.both_signed" : stamps.isEmpty ? "sign.not_signed" : "sign.one_signed")).font(T.body)
        ForEach(SigningParty.allCases, id: \.self) { party in
          SignatureCard(rental: rental, phase: phase, party: party)
        }
        if phase == .back {
          if !closeGuard(rental.signed, closeReason: nil, rules: app.returnRules).ok {
            RentalField(key: "rental.close_reason", text: $reason, limit: app.returnRules[.closeReasonMax], multiline: true)
          }
          if let result { ErrorLine(text: S.t(result)) }
        }
      }
    } bar: {
      if rental.state != .closed {
        if phase == .out {
          RentalButton(key: "sign.done", main: true) { nav.rental = .out(id) }
        } else {
          RentalButton(key: "rental.close", main: true) {
            if let closed = app.closeRental(id, reason: reason) {
              if closed.ok { nav.rental = .packet(id) }
              else { result = "reason.\(closed.reason.rawValue)" }
            } else { result = "err.save" }
          }
        }
      }
    }
    .foregroundStyle(T.p.text)
  }
}

private struct SignatureCard: SwiftUI.View {
  @Environment(AppModel.self) private var app
  let rental: Rental
  let phase: Phase
  let party: SigningParty
  @State private var drawing = false
  @State private var strokes: [[CGPoint]] = []
  @State private var current: [CGPoint] = []
  @State private var failed = false

  var body: some SwiftUI.View {
    let key = "sign.\(party.rawValue)"
    CardBox {
      VStack(alignment: .leading, spacing: T.gap) {
        SectionTitle(S.t(key))
        if drawing {
          GeometryReader { geometry in
            Canvas { context, size in
              context.stroke(Self.path(strokes + [current], size: size), with: .color(T.p.text),
                             style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local).onChanged { value in
              let size = geometry.size
              if size.width > 0 && size.height > 0 {
                current.append(CGPoint(x: min(max(0, value.location.x / size.width), 1),
                                       y: min(max(0, value.location.y / size.height), 1)))
              }
            }.onEnded { _ in
              if current.count > 1 { strokes.append(current) }
              current = []
            })
          }
          .frame(height: 128)
          .background(T.p.background)
          .border(T.p.line)
          .accessibilityLabel(S.t("sign.draw"))
          RentalButtonRow {
            RentalButton(key: "sign.clear") { strokes = []; current = [] }
            RentalButton(key: "sign.done", main: true) { save() }.disabled(strokes.isEmpty)
          }
          RentalButton(key: "common.cancel") { drawing = false; failed = false }
        } else {
          if let signed = party.stamp(in: rental.signed, phase: phase) {
            EvidencePicture(data: app.evidence(Evidence.signature(rental.id, phase: phase, party: party)), key: key, height: 128)
            Text(Dates.saved(signed)).font(T.small)
          } else {
            Text(S.t("sign.not_signed")).font(T.body)
          }
          RentalButton(key: "sign.draw") { strokes = []; current = []; drawing = true }
        }
        if failed { ErrorLine(text: S.t("err.save")) }
      }
    }
  }

  private static func path(_ strokes: [[CGPoint]], size: CGSize) -> Path {
    var path = Path()
    for stroke in strokes {
      if let first = stroke.first {
        path.move(to: CGPoint(x: first.x * size.width, y: first.y * size.height))
        for point in stroke.dropFirst() { path.addLine(to: CGPoint(x: point.x * size.width, y: point.y * size.height)) }
      }
    }
    return path
  }

  private func save() {
    let size = CGSize(width: 540, height: 180)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let png = UIGraphicsImageRenderer(size: size, format: format).pngData { context in
      let pen = context.cgContext
      pen.setStrokeColor(UIColor.black.cgColor)
      pen.setLineWidth(3)
      pen.setLineCap(.round)
      pen.setLineJoin(.round)
      pen.addPath(Self.path(strokes, size: size).cgPath)
      pen.strokePath()
    }
    failed = !app.signRental(rental.id, phase: phase, party: party, drawing: png)
    if !failed { drawing = false }
  }
}
