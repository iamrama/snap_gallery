import Flutter
import UIKit

/// SnapGallery iOS plugin.
///
/// - Custom gallery: PhotoKit (`PHAsset`, `PHCachingImageManager`).
/// - System mode: `PHPickerViewController` (no permission required).
/// - Camera: `UIImagePickerController` writing to the temporary directory.
public class SnapGalleryPlugin: NSObject, FlutterPlugin, SnapGalleryHostApi {
  private let repository = PhotoLibraryRepository()
  private let permissions = PermissionManager()
  private lazy var exporter = AssetExporter(repository: repository)
  private var flutterApi: SnapGalleryFlutterApi?
  private var systemPicker: SystemPickerCoordinator?
  private var camera: CameraCoordinator?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = SnapGalleryPlugin()
    instance.flutterApi = SnapGalleryFlutterApi(binaryMessenger: registrar.messenger())
    instance.repository.onChange = { [weak instance] in
      instance?.flutterApi?.onLibraryChanged { _ in }
    }
    SnapGalleryHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: instance)
    registrar.publish(instance)
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    SnapGalleryHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: nil)
    repository.onChange = nil
    flutterApi = nil
  }

  // MARK: Permissions

  func getPermissionStatus(
    request: PermissionRequestMessage,
    completion: @escaping (Result<PermissionStatusMessage, Error>) -> Void
  ) {
    completion(.success(permissions.status()))
  }

  func requestPermission(
    request: PermissionRequestMessage,
    completion: @escaping (Result<PermissionStatusMessage, Error>) -> Void
  ) {
    permissions.request(completion: completion)
  }

  func manageLimitedAccess(
    request: PermissionRequestMessage,
    completion: @escaping (Result<PermissionStatusMessage, Error>) -> Void
  ) {
    permissions.manageLimited(completion: completion)
  }

  func openAppSettings(completion: @escaping (Result<Void, Error>) -> Void) {
    permissions.openSettings(completion: completion)
  }

  // MARK: Queries

  private func requireAccess() -> Error? {
    switch permissions.status() {
    case .granted, .limited: return nil
    case let status:
      return snapError("permission_denied", "Photo library permission is \(status).")
    }
  }

  func queryAlbums(
    query: AlbumQueryMessage,
    completion: @escaping (Result<[AlbumMessage], Error>) -> Void
  ) {
    if let error = requireAccess() { return completion(.failure(error)) }
    repository.queryAlbums(query.mediaType, completion: completion)
  }

  func queryAssets(
    query: QueryMessage,
    completion: @escaping (Result<MediaPageMessage, Error>) -> Void
  ) {
    if let error = requireAccess() { return completion(.failure(error)) }
    repository.queryAssets(query, completion: completion)
  }

  func loadThumbnail(
    request: ThumbnailRequestMessage,
    completion: @escaping (Result<FlutterStandardTypedData?, Error>) -> Void
  ) {
    if let error = requireAccess() { return completion(.failure(error)) }
    repository.loadThumbnail(request, completion: completion)
  }

  func loadSelectedMedia(
    request: LoadSelectedMessage,
    completion: @escaping (Result<[PickedMediaMessage], Error>) -> Void
  ) {
    if let error = requireAccess() { return completion(.failure(error)) }
    DispatchQueue.global(qos: .userInitiated).async {
      let items = self.repository.loadPicked(request.assetIds)
      DispatchQueue.main.async { completion(.success(items)) }
    }
  }

  func exportToCache(
    request: ExportMessage,
    completion: @escaping (Result<[PickedMediaMessage], Error>) -> Void
  ) {
    exporter.export(uris: request.uris, completion: completion)
  }

  func cancelRequests(requestIds: [String], completion: @escaping (Result<Void, Error>) -> Void) {
    repository.cancel(requestIds)
    completion(.success(()))
  }

  func clearExportCache(completion: @escaping (Result<Void, Error>) -> Void) {
    DispatchQueue.global(qos: .utility).async {
      FileDescriber.clearCaches()
      DispatchQueue.main.async { completion(.success(())) }
    }
  }

  // MARK: System picker & camera

  func openSystemPicker(
    options: SystemPickerMessage,
    completion: @escaping (Result<[PickedMediaMessage]?, Error>) -> Void
  ) {
    if systemPicker?.isActive == true {
      return completion(.failure(snapError("unavailable", "A picker is already open.")))
    }
    guard let controller = snapTopViewController() else {
      return completion(.failure(snapError("unavailable", "No view controller to present from.")))
    }
    let coordinator = SystemPickerCoordinator()
    systemPicker = coordinator
    coordinator.present(options: options, from: controller) { [weak self] result in
      self?.systemPicker = nil
      completion(result)
    }
  }

  func openCamera(
    options: CameraMessage,
    completion: @escaping (Result<PickedMediaMessage?, Error>) -> Void
  ) {
    if camera?.isActive == true {
      return completion(.failure(snapError("unavailable", "The camera is already open.")))
    }
    guard let controller = snapTopViewController() else {
      return completion(.failure(snapError("unavailable", "No view controller to present from.")))
    }
    let coordinator = CameraCoordinator()
    camera = coordinator
    coordinator.present(options: options, from: controller) { [weak self] result in
      self?.camera = nil
      completion(result)
    }
  }
}
