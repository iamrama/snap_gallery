import Photos
import UIKit

/// Maps PhotoKit authorization onto the normalised permission states.
final class PermissionManager {
  static func map(_ status: PHAuthorizationStatus) -> PermissionStatusMessage {
    switch status {
    case .notDetermined: return .notDetermined
    case .restricted: return .restricted
    case .denied: return .denied
    case .authorized: return .granted
    case .limited: return .limited
    @unknown default: return .denied
    }
  }

  func status() -> PermissionStatusMessage {
    return PermissionManager.map(PHPhotoLibrary.authorizationStatus(for: .readWrite))
  }

  /// Prompts only when the status is `.notDetermined`.
  func request(completion: @escaping (Result<PermissionStatusMessage, Error>) -> Void) {
    let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    if current != .notDetermined {
      completion(.success(PermissionManager.map(current)))
      return
    }
    guard Bundle.main.object(forInfoDictionaryKey: "NSPhotoLibraryUsageDescription") != nil else {
      completion(
        .failure(
          snapError(
            "unavailable",
            "Add NSPhotoLibraryUsageDescription to Info.plist to use the custom gallery.")))
      return
    }
    PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
      DispatchQueue.main.async {
        completion(.success(PermissionManager.map(status)))
      }
    }
  }

  /// Presents the limited-library selection UI. Completes with the status
  /// once it is dismissed.
  func manageLimited(completion: @escaping (Result<PermissionStatusMessage, Error>) -> Void) {
    guard PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited else {
      completion(.success(status()))
      return
    }
    guard let vc = snapTopViewController() else {
      completion(.failure(snapError("unavailable", "No view controller to present from.")))
      return
    }
    if #available(iOS 15, *) {
      PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: vc) { _ in
        DispatchQueue.main.async { completion(.success(self.status())) }
      }
    } else {
      PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: vc)
      completion(.success(status()))
    }
  }

  func openSettings(completion: @escaping (Result<Void, Error>) -> Void) {
    guard let url = URL(string: UIApplication.openSettingsURLString) else {
      completion(.failure(snapError("unavailable", "Settings URL is unavailable.")))
      return
    }
    UIApplication.shared.open(url, options: [:]) { _ in
      completion(.success(()))
    }
  }
}
