import SwiftUI

struct RentalButton: View {
  let key: String
  var id: String? = nil
  var main = false
  let action: () -> Void

  var body: some View {
    Button(S.t(key), action: action)
      .buttonStyle(SandbagButtonStyle(kind: main ? .main : .second))
      .accessibilityIdentifier(id ?? key)
  }
}

struct RentalField: View {
  let key: String
  @Binding var text: String
  var limit: Int
  var multiline = false
  var keyboard: UIKeyboardType = .default

  var body: some View {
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

struct EvidencePicture: View {
  let data: Data?
  let key: String
  var height: CGFloat = 280

  var body: some View {
    if let data, let image = UIImage(data: data) {
      Image(uiImage: image).resizable().scaledToFit()
        .frame(maxWidth: .infinity, maxHeight: height)
        .accessibilityLabel(S.t(key))
    }
  }
}
