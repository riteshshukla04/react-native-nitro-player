import AVKit
import Foundation
import NitroModules
import UIKit

final class HybridAudioRoutePicker: HybridAudioRoutePickerSpec {

  // Approximate memory footprint of this instance's reference
  private func getSizeOf(_ object: AnyObject) -> Int {
    // For class instances, MemoryLayout reports the size of the reference (pointer)
    return MemoryLayout.size(ofValue: object)
  }

  var memorySize: Int {
    return getSizeOf(self)
  }

  // One picker view, created once and never destroyed. Since iOS 27 (for an app built with the iOS 27
  // SDK) AVRoutePickerView's dealloc dismisses the system media controls, so a view released right
  // after the tap closes the picker before it shows. Releasing it on a later tap isn't safe either:
  // the dismiss is system-wide and would close the picker that tap has just opened.
  @MainActor private static let pickerView: AVRoutePickerView = {
    let view = AVRoutePickerView(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
    view.alpha = 0
    view.isUserInteractionEnabled = false
    view.accessibilityElementsHidden = true
    return view
  }()

  func showRoutePicker() throws {
    DispatchQueue.main.async {
      // Get the key window
      guard
        let window = UIApplication.shared.connectedScenes
          .compactMap({ $0 as? UIWindowScene })
          .flatMap({ $0.windows })
          .first(where: { $0.isKeyWindow })
      else {
        NitroPlayerLogger.log("HybridAudioRoutePicker", "Could not find key window")
        return
      }

      // The picker is presented from the view's window, so it stays in the current key window
      let routePickerView = Self.pickerView
      if routePickerView.window !== window {
        window.addSubview(routePickerView)
      }

      // Trigger the route picker button programmatically
      guard let button = routePickerView.subviews.lazy.compactMap({ $0 as? UIButton }).first else {
        NitroPlayerLogger.log("HybridAudioRoutePicker", "Could not find the route picker button")
        return
      }
      button.sendActions(for: .touchUpInside)
    }
  }
}
