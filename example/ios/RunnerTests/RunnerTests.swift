import Flutter
import UIKit
import XCTest

@testable import snap_gallery

// Native unit tests for the iOS portion of the plugin.
// Run with: flutter test is NOT used here; open example/ios/Runner.xcworkspace
// in Xcode (or `xcodebuild test`) and run the RunnerTests scheme.
class RunnerTests: XCTestCase {

  func testSanitizeRemovesPathSeparatorsAndLeadingDots() {
    XCTAssertEqual(FileDescriber.sanitize("a/b:c.jpg"), "a_b_c.jpg")
    XCTAssertEqual(FileDescriber.sanitize("..hidden.png"), "hidden.png")
    XCTAssertEqual(FileDescriber.sanitize(""), "media")
    XCTAssertLessThanOrEqual(FileDescriber.sanitize(String(repeating: "x", count: 500)).count, 120)
  }

  func testMimeTypesAreNormalised() {
    XCTAssertEqual(FileDescriber.mimeType(forExtension: "jpg"), "image/jpeg")
    XCTAssertEqual(FileDescriber.mimeType(forExtension: "mov"), "video/quicktime")
    XCTAssertEqual(FileDescriber.mimeType(forExtension: "nope-ext"), "application/octet-stream")
    XCTAssertTrue(FileDescriber.isVideo(extension: "mp4"))
    XCTAssertFalse(FileDescriber.isVideo(extension: "heic"))
  }

  func testPermissionMappingCoversEveryState() {
    XCTAssertEqual(PermissionManager.map(.notDetermined), .notDetermined)
    XCTAssertEqual(PermissionManager.map(.authorized), .granted)
    XCTAssertEqual(PermissionManager.map(.limited), .limited)
    XCTAssertEqual(PermissionManager.map(.denied), .denied)
    XCTAssertEqual(PermissionManager.map(.restricted), .restricted)
  }

  func testDescribingAnImageFileReportsDimensionsAndTemporaryFlag() throws {
    let size = CGSize(width: 40, height: 20)
    UIGraphicsBeginImageContext(size)
    UIColor.red.setFill()
    UIRectFill(CGRect(origin: .zero, size: size))
    let image = UIGraphicsGetImageFromCurrentImageContext()!
    UIGraphicsEndImageContext()
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("snap_test.jpg")
    try image.jpegData(compressionQuality: 0.9)!.write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }

    let info = FileDescriber.describe(fileURL: url, isTemporary: true)
    XCTAssertEqual(info.type, .image)
    XCTAssertEqual(info.width, 40)
    XCTAssertEqual(info.height, 20)
    XCTAssertEqual(info.mimeType, "image/jpeg")
    XCTAssertTrue(info.isTemporary)
    XCTAssertGreaterThan(info.sizeBytes, 0)
  }

  func testExportCopiesFileUrlsIntoTheCacheAndKeepsOrder() throws {
    let tmp = FileManager.default.temporaryDirectory
    let a = tmp.appendingPathComponent("a_test.txt")
    let b = tmp.appendingPathComponent("b_test.txt")
    try "a".write(to: a, atomically: true, encoding: .utf8)
    try "b".write(to: b, atomically: true, encoding: .utf8)
    defer {
      try? FileManager.default.removeItem(at: a)
      try? FileManager.default.removeItem(at: b)
      FileDescriber.clearCaches()
    }
    let exporter = AssetExporter(repository: PhotoLibraryRepository())
    let done = expectation(description: "export")
    exporter.export(uris: [b.absoluteString, a.absoluteString]) { result in
      switch result {
      case .success(let items):
        XCTAssertEqual(items.map { $0.name }, ["b_test.txt", "a_test.txt"])
        XCTAssertTrue(items.allSatisfy { $0.isTemporary && $0.path != nil })
      case .failure(let error):
        XCTFail("unexpected error: \(error)")
      }
      done.fulfill()
    }
    waitForExpectations(timeout: 5)
  }

  func testUnsupportedUriIsReportedNotSwallowed() {
    let exporter = AssetExporter(repository: PhotoLibraryRepository())
    let done = expectation(description: "export")
    exporter.export(uris: ["https://example.com/x.jpg"]) { result in
      if case .failure(let error) = result, let e = error as? PigeonError {
        XCTAssertEqual(e.code, "invalid_argument")
      } else {
        XCTFail("expected an invalid_argument error")
      }
      done.fulfill()
    }
    waitForExpectations(timeout: 5)
  }
}
