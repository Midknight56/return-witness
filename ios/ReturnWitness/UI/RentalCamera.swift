import HybridKit
import SwiftUI
import UIKit

struct RentalCamera: UIViewControllerRepresentable {
  let finish: (UIImage?) -> Void

  func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

  func makeUIViewController(context: Context) -> UIImagePickerController {
    let picker = UIImagePickerController()
    picker.sourceType = .camera
    picker.delegate = context.coordinator
    return picker
  }

  func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

  final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    let finish: (UIImage?) -> Void

    init(finish: @escaping (UIImage?) -> Void) { self.finish = finish }

    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
      finish(info[.originalImage] as? UIImage)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finish(nil) }
  }

  static func photo(_ image: UIImage) -> FilePart? {
    let longest = max(image.size.width, image.size.height)
    guard longest > 0 else { return nil }
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    for edge: CGFloat in [1280, 960, 640, 320] {
      let scale = min(1, edge / longest)
      let size = CGSize(width: max(1, image.size.width * scale), height: max(1, image.size.height * scale))
      let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
        image.draw(in: CGRect(origin: .zero, size: size))
      }
      if let data = resized.jpegData(compressionQuality: 0.8), data.count <= Evidence.maxBytes {
        return FilePart(mimeType: "image/jpeg", data: data)
      }
    }
    return nil
  }
}
