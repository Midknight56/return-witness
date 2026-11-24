import ReturnWitnessLogic
import SwiftUI

struct RentalButton: SwiftUI.View {
  let key: String
  var id: String? = nil
  var main = false
  let action: () -> Void

  var body: some SwiftUI.View {
    Button(S.t(key), action: action)
      .buttonStyle(SandbagButtonStyle(kind: main ? .main : .second))
      .accessibilityIdentifier(id ?? key)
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
        Image(systemName: T.icon.pickMenu).accessibilityHidden(true)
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
