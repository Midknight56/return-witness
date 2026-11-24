import SwiftUI
import UIKit

/// The app mark: two foam slots side by side, the left one filled in lime with a tick (present), the right one an
/// empty dashed magenta slot (missing). Drawn on a 1024 grid; the app icon draws it on the charcoal ground.
struct AppMark: View {
  var size: CGFloat
  var background: Color?
  var slot: Color = T.p.slot
  var tick: Color = T.p.slotText
  var missing: Color = T.p.missing
  var square = false

  var body: some View {
    Canvas { context, frame in
      let k = frame.width / 1024
      if let background {
        let rect = CGRect(origin: .zero, size: frame)
        context.fill(Path(roundedRect: rect, cornerRadius: square ? 0 : frame.width * 0.22), with: .color(background))
      }
      let left = CGRect(x: 172 * k, y: 272 * k, width: 304 * k, height: 480 * k)
      context.fill(Path(roundedRect: left, cornerRadius: 72 * k), with: .color(slot))
      var check = Path()
      check.move(to: CGPoint(x: 252 * k, y: 520 * k))
      check.addLine(to: CGPoint(x: 310 * k, y: 578 * k))
      check.addLine(to: CGPoint(x: 410 * k, y: 456 * k))
      context.stroke(check, with: .color(tick), style: StrokeStyle(lineWidth: 44 * k, lineCap: .round, lineJoin: .round))
      let right = CGRect(x: 548 * k, y: 272 * k, width: 304 * k, height: 480 * k)
      context.stroke(Path(roundedRect: right, cornerRadius: 72 * k), with: .color(missing),
                     style: StrokeStyle(lineWidth: 28 * k, lineCap: .round, dash: [66 * k, 46 * k]))
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

/// The mark beside the app name: the app icon as a tile, as a home screen shows it. The AppMark image set
/// (tools/app_mark.py, from the board's icon SVG) is the icon; without it the drawn mark shows on the page colour.
struct AppTile: View {
  var size: CGFloat

  var body: some View {
    Group {
      if let image = UIImage(named: "AppMark") {
        Image(uiImage: image).resizable().interpolation(.high).scaledToFill()
      } else {
        AppMark(size: size, background: T.p.background, square: true)
      }
    }
    .frame(width: size, height: size)
    .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    .accessibilityHidden(true)
  }
}
