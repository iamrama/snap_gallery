import AVFoundation
import UIKit
import UniformTypeIdentifiers

/// Captures a photo or video with the system camera UI (live preview, front /
/// rear switching, flash, retake / use-photo). The result is written to the
/// app's temporary directory, never to the photo library.
final class CameraCoordinator: NSObject, UIImagePickerControllerDelegate,
  UINavigationControllerDelegate
{
  private var completion: ((Result<PickedMediaMessage?, Error>) -> Void)?

  var isActive: Bool { return completion != nil }

  func present(
    options: CameraMessage,
    from controller: UIViewController,
    completion: @escaping (Result<PickedMediaMessage?, Error>) -> Void
  ) {
    guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
      completion(.failure(snapError("camera_unavailable", "This device has no camera.")))
      return
    }
    guard Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") != nil else {
      completion(
        .failure(
          snapError(
            "unavailable", "Add NSCameraUsageDescription to Info.plist to use the camera.")))
      return
    }
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
      show(options, controller, completion)
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { granted in
        DispatchQueue.main.async {
          if granted {
            self.show(options, controller, completion)
          } else {
            completion(.failure(snapError("permission_denied", "Camera access was denied.")))
          }
        }
      }
    default:
      completion(
        .failure(snapError("permission_denied", "Camera access is denied or restricted.")))
    }
  }

  private func show(
    _ options: CameraMessage, _ controller: UIViewController,
    _ completion: @escaping (Result<PickedMediaMessage?, Error>) -> Void
  ) {
    let picker = UIImagePickerController()
    picker.sourceType = .camera
    picker.mediaTypes = [options.captureVideo ? UTType.movie.identifier : UTType.image.identifier]
    if options.captureVideo { picker.cameraCaptureMode = .video }
    if options.preferFrontCamera && UIImagePickerController.isCameraDeviceAvailable(.front) {
      picker.cameraDevice = .front
    }
    picker.allowsEditing = false
    picker.delegate = self
    self.completion = completion
    controller.present(picker, animated: true)
  }

  private func finish(_ result: Result<PickedMediaMessage?, Error>) {
    guard let completion = completion else { return }
    self.completion = nil
    completion(result)
  }

  private func timestamp() -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyyMMdd_HHmmss"
    return f.string(from: Date())
  }

  func imagePickerController(
    _ picker: UIImagePickerController,
    didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
  ) {
    picker.dismiss(animated: true)
    do {
      try FileManager.default.createDirectory(
        at: FileDescriber.cameraDirectory, withIntermediateDirectories: true)
      if let url = info[.mediaURL] as? URL {
        let destination = FileDescriber.cameraDirectory.appendingPathComponent(
          "VID_\(timestamp()).\(url.pathExtension.isEmpty ? "mov" : url.pathExtension)")
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.copyItem(at: url, to: destination)
        finish(
          .success(
            FileDescriber.describe(
              fileURL: destination, id: "camera:\(destination.lastPathComponent)",
              isTemporary: true)))
      } else if let image = info[.originalImage] as? UIImage {
        guard let data = image.jpegData(compressionQuality: 0.92) else {
          finish(.failure(snapError("export_failed", "Could not encode the captured photo.")))
          return
        }
        let destination = FileDescriber.cameraDirectory.appendingPathComponent(
          "IMG_\(timestamp()).jpg")
        try data.write(to: destination, options: .atomic)
        finish(
          .success(
            FileDescriber.describe(
              fileURL: destination, id: "camera:\(destination.lastPathComponent)",
              isTemporary: true)))
      } else {
        finish(.failure(snapError("unknown", "The camera returned no media.")))
      }
    } catch {
      finish(.failure(snapError("export_failed", "Saving the capture failed: \(error.localizedDescription)")))
    }
  }

  func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
    picker.dismiss(animated: true)
    finish(.success(nil))
  }
}
