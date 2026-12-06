import Foundation
import UIKit

/// Builds a `PigeonError` with one of the documented SnapGallery error codes.
func snapError(_ code: String, _ message: String) -> PigeonError {
  return PigeonError(code: code, message: message, details: nil)
}

/// Top-most view controller of the foreground window scene.
func snapTopViewController() -> UIViewController? {
  let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
  let windows = scenes.flatMap { $0.windows }
  let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first
  var top = window?.rootViewController
  while let presented = top?.presentedViewController {
    top = presented
  }
  return top
}
