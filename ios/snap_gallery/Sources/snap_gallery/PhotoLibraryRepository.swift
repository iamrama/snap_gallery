import Flutter
import Photos
import UIKit
import UniformTypeIdentifiers

/// PhotoKit access for the custom gallery.
///
/// - Queries run on a background queue and use lazily evaluated
///   `PHFetchResult`s, so thousands of assets are never loaded into memory.
/// - Thumbnails go through a `PHCachingImageManager`; requests are cancelable.
/// - Full-resolution data is only touched by the exporter, on demand.
final class PhotoLibraryRepository: NSObject, PHPhotoLibraryChangeObserver {
  static let recentId = "__recent__"

  var onChange: (() -> Void)?

  private let imageManager = PHCachingImageManager()
  private let queue = DispatchQueue(label: "snap_gallery.photokit", qos: .userInitiated, attributes: .concurrent)
  private let lock = NSLock()
  private var imageRequests: [String: PHImageRequestID] = [:]
  private var cancelledQueries = Set<String>()
  private var observing = false
  private var debounce: DispatchWorkItem?

  override init() {
    super.init()
    imageManager.allowsCachingHighQualityImages = false
  }

  deinit {
    if observing { PHPhotoLibrary.shared().unregisterChangeObserver(self) }
  }

  // MARK: Change observation

  func startObserving() {
    lock.lock()
    defer { lock.unlock() }
    guard !observing else { return }
    PHPhotoLibrary.shared().register(self)
    observing = true
  }

  func photoLibraryDidChange(_ changeInstance: PHChange) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      self.debounce?.cancel()
      let item = DispatchWorkItem { [weak self] in self?.onChange?() }
      self.debounce = item
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: item)
    }
  }

  // MARK: Cancellation

  func cancel(_ requestIds: [String]) {
    lock.lock()
    for id in requestIds {
      cancelledQueries.insert(id)
      if let imageId = imageRequests.removeValue(forKey: id) {
        imageManager.cancelImageRequest(imageId)
      }
    }
    lock.unlock()
  }

  private func isCancelled(_ id: String) -> Bool {
    lock.lock()
    defer { lock.unlock() }
    return cancelledQueries.contains(id)
  }

  private func finish(_ id: String) {
    lock.lock()
    cancelledQueries.remove(id)
    imageRequests.removeValue(forKey: id)
    lock.unlock()
  }

  // MARK: Fetch helpers

  private func fetchOptions(
    _ type: PickMediaTypeMessage, _ sort: SortOrderMessage = .newestFirst
  ) -> PHFetchOptions {
    let options = PHFetchOptions()
    options.sortDescriptors = [
      NSSortDescriptor(key: "creationDate", ascending: sort == .oldestFirst)
    ]
    let image = PHAssetMediaType.image.rawValue
    let video = PHAssetMediaType.video.rawValue
    switch type {
    case .images: options.predicate = NSPredicate(format: "mediaType == %d", image)
    case .videos: options.predicate = NSPredicate(format: "mediaType == %d", video)
    case .imagesAndVideos:
      options.predicate = NSPredicate(format: "mediaType == %d OR mediaType == %d", image, video)
    }
    return options
  }

  private func fetchResult(
    albumId: String?, options: PHFetchOptions
  ) -> PHFetchResult<PHAsset> {
    guard let albumId = albumId, albumId != PhotoLibraryRepository.recentId else {
      return PHAsset.fetchAssets(with: options)
    }
    let collections = PHAssetCollection.fetchAssetCollections(
      withLocalIdentifiers: [albumId], options: nil)
    guard let collection = collections.firstObject else {
      return PHAsset.fetchAssets(withLocalIdentifiers: [], options: options)
    }
    return PHAsset.fetchAssets(in: collection, options: options)
  }

  func asset(withId id: String) -> PHAsset? {
    return PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
  }

  static func fileName(of asset: PHAsset) -> String {
    return PHAssetResource.assetResources(for: asset).first?.originalFilename ?? ""
  }

  private func message(for asset: PHAsset, name: String = "") -> AssetMessage {
    let video = asset.mediaType == .video
    return AssetMessage(
      id: asset.localIdentifier,
      type: video ? .video : .image,
      width: Int64(asset.pixelWidth),
      height: Int64(asset.pixelHeight),
      durationMs: video ? Int64(asset.duration * 1000) : 0,
      createdAtMs: Int64((asset.creationDate?.timeIntervalSince1970 ?? 0) * 1000),
      mimeType: "",
      name: name,
      sizeBytes: 0
    )
  }

  // MARK: Queries

  func queryAssets(
    _ q: QueryMessage, completion: @escaping (Result<MediaPageMessage, Error>) -> Void
  ) {
    queue.async {
      defer { self.finish(q.requestId) }
      let result = self.fetchResult(albumId: q.albumId, options: self.fetchOptions(q.mediaType, q.sort))
      let total = result.count
      var offset = Int(q.cursor ?? "0") ?? 0
      let pageSize = max(1, min(500, Int(q.pageSize)))
      let needle = q.searchQuery?.trimmingCharacters(in: .whitespaces).lowercased()
      var assets: [AssetMessage] = []
      assets.reserveCapacity(pageSize)
      var scanned = 0
      while offset < total && assets.count < pageSize {
        scanned += 1
        if scanned % 100 == 0 && self.isCancelled(q.requestId) { break }
        let asset = result.object(at: offset)
        offset += 1
        if let needle = needle, !needle.isEmpty {
          let name = PhotoLibraryRepository.fileName(of: asset)
          if !name.lowercased().contains(needle) { continue }
          assets.append(self.message(for: asset, name: name))
        } else {
          assets.append(self.message(for: asset))
        }
      }
      let cancelled = self.isCancelled(q.requestId)
      DispatchQueue.main.async {
        if cancelled {
          completion(.failure(snapError("cancelled", "Request was cancelled.")))
          return
        }
        self.startObserving()
        let hasSearch = !(needle ?? "").isEmpty
        completion(
          .success(
            MediaPageMessage(
              assets: assets,
              nextCursor: offset < total ? String(offset) : nil,
              totalCount: hasSearch ? 0 : Int64(total))))
      }
    }
  }

  func queryAlbums(
    _ type: PickMediaTypeMessage, completion: @escaping (Result<[AlbumMessage], Error>) -> Void
  ) {
    queue.async {
      let options = self.fetchOptions(type)
      let all = PHAsset.fetchAssets(with: options)
      guard all.count > 0 else {
        DispatchQueue.main.async { completion(.success([])) }
        return
      }
      var albums: [AlbumMessage] = [
        AlbumMessage(
          id: PhotoLibraryRepository.recentId, name: "Recent", assetCount: Int64(all.count),
          coverAssetId: all.firstObject?.localIdentifier)
      ]
      let skipped: Set<PHAssetCollectionSubtype> = [
        .smartAlbumUserLibrary, .smartAlbumRecentlyAdded, .smartAlbumAllHidden,
      ]
      var smart: [AlbumMessage] = []
      PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .any, options: nil)
        .enumerateObjects { collection, _, _ in
          if skipped.contains(collection.assetCollectionSubtype) { return }
          let assets = PHAsset.fetchAssets(in: collection, options: options)
          guard assets.count > 0 else { return }
          smart.append(
            AlbumMessage(
              id: collection.localIdentifier, name: collection.localizedTitle ?? "Album",
              assetCount: Int64(assets.count), coverAssetId: assets.firstObject?.localIdentifier))
        }
      var user: [AlbumMessage] = []
      PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        .enumerateObjects { collection, _, _ in
          let assets = PHAsset.fetchAssets(in: collection, options: options)
          guard assets.count > 0 else { return }
          user.append(
            AlbumMessage(
              id: collection.localIdentifier, name: collection.localizedTitle ?? "Album",
              assetCount: Int64(assets.count), coverAssetId: assets.firstObject?.localIdentifier))
        }
      user.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
      albums.append(contentsOf: smart)
      albums.append(contentsOf: user)
      DispatchQueue.main.async {
        self.startObserving()
        completion(.success(albums))
      }
    }
  }

  // MARK: Thumbnails

  func loadThumbnail(
    _ r: ThumbnailRequestMessage,
    completion: @escaping (Result<FlutterStandardTypedData?, Error>) -> Void
  ) {
    guard let asset = asset(withId: r.assetId) else {
      completion(.failure(snapError("asset_not_found", "Asset \(r.assetId) does not exist.")))
      return
    }
    let options = PHImageRequestOptions()
    options.deliveryMode = .highQualityFormat
    options.resizeMode = .fast
    options.isNetworkAccessAllowed = false
    options.isSynchronous = false
    let size = CGSize(width: max(32, min(2048, Int(r.width))), height: max(32, min(2048, Int(r.height))))
    let requestId = r.requestId
    let id = imageManager.requestImage(
      for: asset, targetSize: size, contentMode: .aspectFill, options: options
    ) { [weak self] image, info in
      self?.finish(requestId)
      if (info?[PHImageCancelledKey] as? Bool) == true {
        completion(.failure(snapError("cancelled", "Request was cancelled.")))
        return
      }
      if let error = info?[PHImageErrorKey] as? Error {
        completion(
          .failure(snapError("unknown", "Thumbnail failed: \(error.localizedDescription)")))
        return
      }
      if let data = image?.jpegData(compressionQuality: 0.85) {
        completion(.success(FlutterStandardTypedData(bytes: data)))
      } else {
        completion(.success(nil))
      }
    }
    lock.lock()
    imageRequests[requestId] = id
    lock.unlock()
  }

  // MARK: Selected media

  func loadPicked(_ ids: [String]) -> [PickedMediaMessage] {
    let fetched = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
    var byId: [String: PHAsset] = [:]
    fetched.enumerateObjects { asset, _, _ in byId[asset.localIdentifier] = asset }
    return ids.compactMap { id in
      guard let asset = byId[id] else { return nil }
      let name = PhotoLibraryRepository.fileName(of: asset)
      let ext = (name as NSString).pathExtension
      let video = asset.mediaType == .video
      return PickedMediaMessage(
        id: id,
        uri: "ph://\(id)",
        path: nil,
        name: name.isEmpty ? id.replacingOccurrences(of: "/", with: "_") : name,
        mimeType: FileDescriber.mimeType(forExtension: ext),
        type: video ? .video : .image,
        width: Int64(asset.pixelWidth),
        height: Int64(asset.pixelHeight),
        durationMs: video ? Int64(asset.duration * 1000) : 0,
        sizeBytes: 0,
        createdAtMs: Int64((asset.creationDate?.timeIntervalSince1970 ?? 0) * 1000),
        isTemporary: false)
    }
  }
}
