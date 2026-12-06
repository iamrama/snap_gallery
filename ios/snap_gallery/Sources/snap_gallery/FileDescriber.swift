import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Describes local files (system-picker results, camera captures, exports)
/// as `PickedMediaMessage`s. Also owns the app-cache directories.
enum FileDescriber {
  static let exportFolderName = "snap_gallery_export"
  static let cameraFolderName = "snap_gallery_camera"

  static var exportDirectory: URL {
    return URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
      .appendingPathComponent(exportFolderName, isDirectory: true)
  }

  static var cameraDirectory: URL {
    return URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
      .appendingPathComponent(cameraFolderName, isDirectory: true)
  }

  static func clearCaches() {
    try? FileManager.default.removeItem(at: exportDirectory)
    try? FileManager.default.removeItem(at: cameraDirectory)
  }

  /// Creates `<exportDir>/<uuid>/` and returns the destination file URL.
  static func makeExportDestination(fileName: String) throws -> URL {
    let folder = exportDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder.appendingPathComponent(sanitize(fileName))
  }

  static func sanitize(_ name: String) -> String {
    let illegal = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
    let cleaned = name.components(separatedBy: illegal).joined(separator: "_")
      .trimmingCharacters(in: .whitespaces)
    let trimmed = String(cleaned.drop(while: { $0 == "." }))
    return trimmed.isEmpty ? "media" : String(trimmed.prefix(120))
  }

  static func mimeType(forExtension ext: String) -> String {
    if let type = UTType(filenameExtension: ext), let mime = type.preferredMIMEType {
      return mime
    }
    return "application/octet-stream"
  }

  static func isVideo(extension ext: String) -> Bool {
    guard let type = UTType(filenameExtension: ext) else { return false }
    return type.conforms(to: .movie) || type.conforms(to: .video)
  }

  static func fileSize(_ url: URL) -> Int64 {
    let values = try? url.resourceValues(forKeys: [.fileSizeKey])
    return Int64(values?.fileSize ?? 0)
  }

  /// Pixel size (orientation applied) of an image file, or (0, 0).
  static func imageSize(_ url: URL) -> (Int64, Int64) {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let w = props[kCGImagePropertyPixelWidth] as? Int,
      let h = props[kCGImagePropertyPixelHeight] as? Int
    else { return (0, 0) }
    let orientation = (props[kCGImagePropertyOrientation] as? Int) ?? 1
    return (5...8).contains(orientation) ? (Int64(h), Int64(w)) : (Int64(w), Int64(h))
  }

  /// Pixel size (transform applied) and duration (ms) of a video file.
  static func videoInfo(_ url: URL) -> (Int64, Int64, Int64) {
    let asset = AVURLAsset(url: url)
    let durationMs = Int64(max(0, CMTimeGetSeconds(asset.duration)) * 1000)
    guard let track = asset.tracks(withMediaType: .video).first else { return (0, 0, durationMs) }
    let size = track.naturalSize.applying(track.preferredTransform)
    return (Int64(abs(size.width)), Int64(abs(size.height)), durationMs)
  }

  /// Describes a local file. `id` defaults to the file URL string.
  static func describe(
    fileURL url: URL, id: String? = nil, isTemporary: Bool, nameOverride: String? = nil
  ) -> PickedMediaMessage {
    let ext = url.pathExtension
    let video = isVideo(extension: ext)
    var width: Int64 = 0
    var height: Int64 = 0
    var duration: Int64 = 0
    if video {
      (width, height, duration) = videoInfo(url)
    } else {
      (width, height) = imageSize(url)
    }
    return PickedMediaMessage(
      id: id ?? url.absoluteString,
      uri: url.absoluteString,
      path: url.path,
      name: nameOverride ?? url.lastPathComponent,
      mimeType: mimeType(forExtension: ext),
      type: video ? .video : .image,
      width: width,
      height: height,
      durationMs: duration,
      sizeBytes: fileSize(url),
      createdAtMs: Int64(Date().timeIntervalSince1970 * 1000),
      isTemporary: isTemporary
    )
  }
}
