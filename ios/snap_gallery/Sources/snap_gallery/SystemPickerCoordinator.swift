import Flutter
import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// Presents `PHPickerViewController`. Needs no photo-library permission.
///
/// `PHPicker` only hands out temporary file representations that are valid
/// for the duration of the callback, so every selected item is copied into
/// the app's temporary export directory before the result is reported.
final class SystemPickerCoordinator: NSObject, PHPickerViewControllerDelegate,
  UIAdaptivePresentationControllerDelegate
{
  private var completion: ((Result<[PickedMediaMessage]?, Error>) -> Void)?

  var isActive: Bool { return completion != nil }

  func present(
    options: SystemPickerMessage,
    from controller: UIViewController,
    completion: @escaping (Result<[PickedMediaMessage]?, Error>) -> Void
  ) {
    var config = PHPickerConfiguration()
    config.selectionLimit = options.allowMultiple ? max(1, Int(options.maxCount)) : 1
    switch options.mediaType {
    case .images: config.filter = .images
    case .videos: config.filter = .videos
    case .imagesAndVideos: config.filter = .any(of: [.images, .videos])
    }
    if #available(iOS 15, *) {
      // Preserve the order in which the user tapped the items.
      config.selection = .ordered
    }
    let picker = PHPickerViewController(configuration: config)
    picker.delegate = self
    picker.presentationController?.delegate = self
    self.completion = completion
    controller.present(picker, animated: true)
  }

  private func finish(_ result: Result<[PickedMediaMessage]?, Error>) {
    guard let completion = completion else { return }
    self.completion = nil
    completion(result)
  }

  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    finish(.success(nil))
  }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    if results.isEmpty {
      finish(.success(nil))
      return
    }
    var items = [PickedMediaMessage?](repeating: nil, count: results.count)
    var firstError: Error?
    let lock = NSLock()
    let group = DispatchGroup()

    for (index, result) in results.enumerated() {
      let provider = result.itemProvider
      let typeId =
        provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier)
        ? UTType.movie.identifier : UTType.image.identifier
      group.enter()
      provider.loadFileRepresentation(forTypeIdentifier: typeId) { url, error in
        defer { group.leave() }
        guard let url = url else {
          lock.lock()
          if firstError == nil {
            firstError = snapError(
              "export_failed",
              "Could not load the selected item: \(error?.localizedDescription ?? "unknown error")")
          }
          lock.unlock()
          return
        }
        do {
          // The file at `url` is deleted when this closure returns: copy now.
          let ext = url.pathExtension
          var name = provider.suggestedName ?? url.deletingPathExtension().lastPathComponent
          if !ext.isEmpty && (name as NSString).pathExtension.lowercased() != ext.lowercased() {
            name += ".\(ext)"
          }
          let destination = try FileDescriber.makeExportDestination(fileName: name)
          try FileManager.default.copyItem(at: url, to: destination)
          let item = FileDescriber.describe(
            fileURL: destination, id: result.assetIdentifier ?? destination.absoluteString,
            isTemporary: true)
          lock.lock()
          items[index] = item
          lock.unlock()
        } catch {
          lock.lock()
          if firstError == nil {
            firstError = snapError("export_failed", "Copy failed: \(error.localizedDescription)")
          }
          lock.unlock()
        }
      }
    }

    group.notify(queue: .main) { [weak self] in
      if let error = firstError {
        self?.finish(.failure(error))
      } else {
        self?.finish(.success(items.compactMap { $0 }))
      }
    }
  }
}
