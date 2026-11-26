import ReturnWitnessLogic
import HybridKit
import SwiftUI

struct RentalButton: SwiftUI.View {
  let key: String
  var id: String? = nil
  var main = false
  /// An icon before the words, or after them when `iconAfter` (Next and Missing parts point on).
  var icon: String? = nil
  var iconAfter = false
  let action: () -> Void

  var body: some SwiftUI.View {
    Button(action: action) { IconWords(key: key, icon: icon, iconAfter: iconAfter) }
      .buttonStyle(SandbagButtonStyle(kind: main ? .main : .second))
      .accessibilityLabel(S.t(key))
      .accessibilityIdentifier(id ?? key)
  }
}

/// A button's words with an optional icon, 6 apart. The icon is hidden from VoiceOver.
struct IconWords: SwiftUI.View {
  let key: String
  var icon: String?
  var iconAfter = false

  var body: some SwiftUI.View {
    HStack(spacing: T.space.snug) {
      if let icon, !iconAfter { SymbolIcon(icon) }
      Text(S.t(key))
      if let icon, iconAfter { SymbolIcon(icon) }
    }
  }
}

/// An underlined word button in capitals, for "Skip": no outline, at least 48 high.
struct LinkWordButton: SwiftUI.View {
  let key: String
  var id: String? = nil
  let action: () -> Void
  @Environment(\.isEnabled) private var enabled

  var body: some SwiftUI.View {
    Button(action: action) {
      Text(S.t(key)).font(T.button).textCase(.uppercase).tracking(T.caps(T.buttonSize)).underline()
        .foregroundStyle(enabled ? T.p.text : T.p.secondText)
        .padding(.horizontal, T.space.cozy)
        .frame(minWidth: T.size.touch, minHeight: T.size.field)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(S.t(key))
    .accessibilityIdentifier(id ?? key)
  }
}

/// "Previous" and "Next" between slots: capitals with a chevron, no outline, at least 44 high. Off, the words and the
/// chevron take the second colour.
struct StepButton: SwiftUI.View {
  let key: String
  var forward = false
  let action: () -> Void
  @Environment(\.isEnabled) private var enabled

  var body: some SwiftUI.View {
    Button(action: action) {
      HStack(spacing: T.space.hair) {
        if !forward { SymbolIcon(T.icon.chevronLeft) }
        Text(S.t(key)).font(T.button).textCase(.uppercase).tracking(T.caps(T.buttonSize)).fixedSize()
        if forward { SymbolIcon(T.icon.chevronRight) }
      }
      .foregroundStyle(enabled ? T.p.text : T.p.secondText)
      .frame(minWidth: T.size.touch, minHeight: T.size.touch)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(S.t(key))
    .accessibilityIdentifier(key)
  }
}

/// A small outlined button with an icon, in the chip type: Zoom and Print beside the pair board title.
struct SmallOutlineButton: SwiftUI.View {
  let key: String
  let icon: String
  let action: () -> Void
  @Environment(\.isEnabled) private var enabled

  var body: some SwiftUI.View {
    let shape = RoundedRectangle(cornerRadius: T.radius.control)
    Button(action: action) {
      HStack(spacing: T.space.tight) {
        SymbolIcon(icon, scale: T.iconSize.chip)
        Text(S.t(key)).font(T.chip)
      }
      .foregroundStyle(enabled ? T.p.text : T.p.secondOnRaised)
      .padding(.leading, T.space.cozy)
      .padding(.trailing, T.gap)
      .frame(minHeight: T.size.touch)
      .background(shape.fill(enabled ? Color.clear : T.p.raised))
      .overlay(shape.strokeBorder(enabled ? T.p.line : T.p.secondOnRaised,
                                  style: StrokeStyle(lineWidth: T.stroke.edge, dash: enabled ? [] : T.stroke.dash)))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(S.t(key))
    .accessibilityIdentifier(key)
  }
}

// MARK: Foam

/// A slot cut into the foam: the foam colour, corner 14, a shadow pressed in at the top edge.
struct FoamSlot<Content: SwiftUI.View>: SwiftUI.View {
  var padding: CGFloat = T.gap
  @ViewBuilder var content: () -> Content

  var body: some SwiftUI.View {
    let shape = RoundedRectangle(cornerRadius: T.radius.card)
    content()
      .padding(padding)
      .frame(maxWidth: .infinity, alignment: .topLeading)
      .background(shape.fill(T.p.foam))
      .overlay(shape.strokeBorder(T.p.shade.opacity(0.25), lineWidth: T.stroke.hairline))
      .overlay(alignment: .top) {
        shape.stroke(T.p.shade.opacity(0.35), lineWidth: 3).blur(radius: 2).offset(y: 1.5).mask(shape)
          .allowsHitTesting(false)
      }
  }
}

/// A part's state in words and an icon: present (lime with a tick) or a mark (sand with a flag).
struct StateChip: SwiftUI.View {
  enum Kind { case present, mark }
  let text: String
  var kind: Kind = .present

  var body: some SwiftUI.View {
    HStack(alignment: .firstTextBaseline, spacing: T.space.tight) {
      SymbolIcon(kind == .present ? T.icon.check : T.icon.flag, scale: T.iconSize.chip)
      Text(text).font(T.chip).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }
    .foregroundStyle(kind == .present ? T.p.slotText : T.p.waitingText)
    .padding(.vertical, T.space.tight)
    .padding(.leading, T.space.chipLead)
    .padding(.trailing, T.space.chip)
    .frame(minHeight: T.chipHeight)
    .background(RoundedRectangle(cornerRadius: kind == .present ? T.radius.card : T.radius.control)
      .fill(kind == .present ? T.p.slot : T.p.waiting))
    .accessibilityElement(children: .combine)
  }
}

/// A small tag in the raised colour: the view of a part ("Front").
struct ViewTag: SwiftUI.View {
  let text: String

  var body: some SwiftUI.View {
    Text(text).font(T.chip).foregroundStyle(T.p.secondOnRaised)
      .padding(.horizontal, T.space.cozy).padding(.vertical, T.space.hair)
      .background(RoundedRectangle(cornerRadius: T.radius.tile).fill(T.p.raised))
  }
}

/// The foam tray: one slot per expected part. A part that came back fills its slot in lime with a tick; one that did
/// not is a dashed magenta slot. The words beside the tray carry the counts, so the tray is hidden from VoiceOver.
struct FoamTray: SwiftUI.View {
  let expected: Int
  let back: Int
  let skipped: Int
  /// More slots than this draw as this many, so a big kit still fits.
  static let most = 24

  var body: some SwiftUI.View {
    let total = min(expected, Self.most)
    let counted = expected - skipped
    let filled = min(back, counted)
    FoamSlot(padding: T.space.cozy) {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: T.space.cozy), count: 4), spacing: T.space.cozy) {
        ForEach(0..<total, id: \.self) { i in
          let shape = RoundedRectangle(cornerRadius: T.radius.control)
          if i < filled {
            shape.fill(T.p.slot).frame(height: T.size.field)
              .overlay(SymbolIcon(T.icon.check).foregroundStyle(T.p.slotText))
          } else {
            shape.strokeBorder(i < counted ? T.p.missing : T.p.hair,
                               style: StrokeStyle(lineWidth: T.stroke.edge, dash: T.stroke.dash))
              .frame(height: T.size.field)
          }
        }
      }
    }
    .accessibilityHidden(true)
  }
}

/// Buttons side by side, stacked at accessibility text sizes so no word is cut inside a narrow button.
struct RentalButtonRow<Content: SwiftUI.View>: SwiftUI.View {
  @Environment(\.dynamicTypeSize) private var textSize
  @ViewBuilder var content: () -> Content

  var body: some SwiftUI.View {
    let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: T.gap)) : AnyLayout(HStackLayout(spacing: T.gap))
    layout { content() }
  }
}

/// A kit choice whose shown name wraps at large text sizes (a menu style Picker clips a long name to one line).
struct KitMenu: SwiftUI.View {
  let label: String
  let kits: [Kit]
  @Binding var selection: String

  var body: some SwiftUI.View {
    Menu {
      Picker(label, selection: $selection) {
        ForEach(kits, id: \.id) { Text($0.name).tag($0.id) }
      }
    } label: {
      HStack(spacing: T.gap) {
        Text(kits.first { $0.id == selection }?.name ?? "").multilineTextAlignment(.leading)
          .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
        SymbolIcon(T.icon.pickMenu)
      }
      .padding(.vertical, T.space.snug)
    }
    .accessibilityLabel(label)
  }
}

struct RentalField: SwiftUI.View {
  let key: String
  @Binding var text: String
  var limit: Int
  var multiline = false
  var keyboard: UIKeyboardType = .default

  var body: some SwiftUI.View {
    FieldBox(label: S.t(key)) {
      if multiline {
        TextEditor(text: $text)
          .scrollContentBackground(.hidden)
          .frame(minHeight: 84)
          .accessibilityLabel(S.t(key))
          .accessibilityIdentifier(key)
      } else {
        TextField(S.t(key), text: $text, prompt: Text(""))
          .keyboardType(keyboard)
          .accessibilityLabel(S.t(key))
          .accessibilityIdentifier(key)
      }
    }
    .onChange(of: text) { _, value in
      if value.unicodeScalars.count > limit { text = String(value.unicodeScalars.prefix(limit)) }
    }
  }
}

struct EvidencePicture: SwiftUI.View {
  let data: Data?
  let key: String
  var height: CGFloat = 280

  var body: some SwiftUI.View {
    if let data, let image = UIImage(data: data) {
      Image(uiImage: image).resizable().scaledToFit()
        .frame(maxWidth: .infinity, maxHeight: height)
        .accessibilityLabel(S.t(key))
    }
  }
}

/// Missing words in the missing colour with the error icon, so the state is never colour alone.
struct MissingWords: SwiftUI.View {
  let text: String
  var font: Font = T.chip

  var body: some SwiftUI.View {
    HStack(alignment: .firstTextBaseline, spacing: T.space.tight) {
      SymbolIcon(T.icon.missing, scale: T.iconSize.chip)
      Text(text).font(font).fixedSize(horizontal: false, vertical: true)
    }
    .foregroundStyle(T.p.missing)
    .accessibilityElement(children: .combine)
  }
}

/// The empty photo slot: stripes of raised and foam, 10 points each, at 135 degrees. Decoration only.
struct FoamStripes: SwiftUI.View {
  var body: some SwiftUI.View {
    Canvas { ctx, size in
      ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(T.p.foam))
      var x = -size.height
      while x < size.width {
        var p = Path()
        p.move(to: CGPoint(x: x, y: size.height))
        p.addLine(to: CGPoint(x: x + 10, y: size.height))
        p.addLine(to: CGPoint(x: x + 10 + size.height, y: 0))
        p.addLine(to: CGPoint(x: x + size.height, y: 0))
        p.closeSubpath()
        ctx.fill(p, with: .color(T.p.raised))
        x += 20
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: T.radius.card))
    .accessibilityHidden(true)
  }
}

/// Previous at the left and Next at the right; stacked, each at its own edge, when one line is too narrow.
struct StepRow<Previous: SwiftUI.View, Next: SwiftUI.View>: SwiftUI.View {
  @ViewBuilder var previous: () -> Previous
  @ViewBuilder var next: () -> Next

  var body: some SwiftUI.View {
    ViewThatFits(in: .horizontal) {
      HStack { previous(); Spacer(minLength: T.gap); next() }
      VStack(spacing: T.gap) {
        previous().frame(maxWidth: .infinity, alignment: .leading)
        next().frame(maxWidth: .infinity, alignment: .trailing)
      }
    }
  }
}

/// A whole number with a minus and a plus: two square buttons (never under 44 points, growing with the icon), the
/// words and the count beside them or above them when the line is too narrow. It takes the place of the system
/// stepper, whose buttons are 32 points high.
struct QuantityStepper: SwiftUI.View {
  let label: String
  @Binding var value: Int
  let range: ClosedRange<Int>
  @ScaledMetric(relativeTo: .body) private var grow: CGFloat = T.iconSize.base

  var body: some SwiftUI.View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: T.gap) { words; Spacer(minLength: 0); buttons }
      VStack(alignment: .leading, spacing: T.space.snug) { words; buttons }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private var words: some SwiftUI.View {
    Text("\(label) \(value)").font(T.body).foregroundStyle(T.p.text).multilineTextAlignment(.leading)
  }

  private var buttons: some SwiftUI.View {
    HStack(spacing: T.space.cozy) {
      step(T.icon.minus, "Decrement", enabled: value > range.lowerBound) { value -= 1 }  // words-ok: accessibility name, as the system stepper said
      step(T.icon.plus, "Increment", enabled: value < range.upperBound) { value += 1 }  // words-ok: accessibility name, as the system stepper said
    }
  }

  private func step(_ icon: String, _ name: String, enabled: Bool, _ action: @escaping () -> Void) -> some SwiftUI.View {
    let side = max(T.size.touch, (T.iconSize.base + grow) * 1.6)
    let shape = RoundedRectangle(cornerRadius: T.radius.control)
    return Button(action: action) {
      SymbolIcon(icon)
        .foregroundStyle(enabled ? T.p.text : T.p.secondOnRaised)
        .frame(width: side, height: side)
        .overlay(shape.strokeBorder(enabled ? T.p.line : T.p.secondOnRaised,
                                    style: StrokeStyle(lineWidth: T.stroke.edge, dash: enabled ? [] : T.stroke.dash)))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(!enabled)
    .accessibilityLabel("\(label) \(value), \(name)")
  }
}

struct ReadModelCard: SwiftUI.View {
  @Environment(AppModel.self) private var app
  let busy: Bool
  let onType: () -> Void

  var body: some SwiftUI.View {
    CardBox {
      VStack(alignment: .leading, spacing: T.space.snug) {
        Text(S.t("gate.not_ready")).font(T.bodyBold)
        Text(ModelGate.defaultSentence(app.gateState)).font(T.small)
        RentalButton(key: "gate.type_it", action: onType).disabled(busy)
      }
    }
    .accessibilityIdentifier("model-missing")
  }
}

struct ReadNotices: SwiftUI.View {
  let notices: [String]

  var body: some SwiftUI.View {
    if !notices.isEmpty {
      VStack(alignment: .leading, spacing: T.space.snug) {
        ForEach(notices.indices, id: \.self) { index in
          Text(verbatim: notices[index]).font(T.body).fixedSize(horizontal: false, vertical: true)
        }
      }
      .accessibilityElement(children: .combine)
    }
  }
}
