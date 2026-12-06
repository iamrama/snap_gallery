import Photos
import UIKit

/// Copies selected assets into the app's temporary directory. The plugin
/// never writes to permanent storage.
final class AssetExporter {
  private let repository: PhotoLibraryRepository

  init(repository: PhotoLibraryRepository) {
    self.repository = repository
  }

  private func primaryResource(for asset: PHAsset) -> PHAssetResource? {
    let resources = PHAssetResource.assetResources(for: asset)
    if asset.mediaType == .video {
      return resources.first { $0.type == .fullSizeVideo }
        ?? resources.first { $0.type == .video } ?? resources.first
    }
    return resources.first { $0.type == .fullSizePhoto }
      ?? resources.first { $0.type == .photo } ?? resources.first
  }

  /// Exports each URI (`ph://<id>` or `file://`) preserving order.
  func export(
    uris: [String], completion: @escaping (Result<[PickedMediaMessage], Error>) -> Void
  ) {
    var results = [PickedMediaMessage?](repeating: nil, count: uris.count)
    var firstError: Error?
    let lock = NSLock()
    let group = DispatchGroup()

    func record(_ index: Int, _ item: PickedMediaMessage?, _ error: Error?) {
      lock.lock()
      if let item = item { results[index] = item }
      if let error = error, firstError == nil { firstError = error }
      lock.unlock()
    }

    for (index, raw) in uris.enumerated() {
      if raw.hasPrefix("ph://") {
        let id = String(raw.dropFirst("ph://".count))
        guard let asset = repository.asset(withId: id) else {
          record(index, nil, snapError("asset_not_found", "Asset \(id) does not exist."))
          continue
        }
        guard let resource = primaryResource(for: asset) else {
          record(index, nil, snapError("export_failed", "Asset \(id) has no exportable data."))
          continue
        }
        let destination: URL
        do {
          destination = try FileDescriber.makeExportDestination(fileName: resource.originalFilename)
        } catch {
          record(index, nil, snapError("export_failed", "Cannot create cache folder: \(error.localizedDescription)"))
          continue
        }
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = false
        group.enter()
        PHAssetResourceManager.default().writeData(for: resource, toFile: destination, options: options) { error in
          defer { group.leave() }
          if let error = error {
            try? FileManager.default.removeItem(at: destination.deletingLastPathComponent())
            record(
              index, nil,
              snapError(
                "export_failed",
                "Export of \(id) failed (is it stored in iCloud only?): \(error.localizedDescription)"))
            return
          }
          var item = FileDescriber.describe(fileURL: destination, id: id, isTemporary: true)
          item.createdAtMs = Int64((asset.creationDate?.timeIntervalSince1970 ?? 0) * 1000)
          if item.width == 0 { item.width = Int64(asset.pixelWidth) }
          if item.height == 0 { item.height = Int64(asset.pixelHeight) }
          record(index, item, nil)
        }
      } else if let url = URL(string: raw), url.isFileURL {
        do {
          let destination = try FileDescriber.makeExportDestination(fileName: url.lastPathComponent)
          try FileManager.default.copyItem(at: url, to: destination)
          record(index, FileDescriber.describe(fileURL: destination, isTemporary: true), nil)
        } catch {
          record(index, nil, snapError("export_failed", "Copy failed: \(error.localizedDescription)"))
        }
      } else {
        record(index, nil, snapError("invalid_argument", "Unsupported URI: \(raw)"))
      }
    }

    group.notify(queue: .main) {
      if let error = firstError {
        completion(.failure(error))
      } else {
        completion(.success(results.compactMap { $0 }))
      }
    }
  }
}
