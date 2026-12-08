//
//  Created by Vonage on 4/12/26.
//

import OpenTok
import UIKit
import os

/// Tracks the app's interface orientation so off-main capture code can tag each frame.
///
/// ScreenCaptureKit on iOS always delivers the display in its native portrait layout and does
/// not attach a rotation, so the receiver needs the orientation from the interface instead.
final class InterfaceOrientationObserver: @unchecked Sendable {
    private let state = OSAllocatedUnfairLock(initialState: OTVideoOrientation.up)
    /// Touched on the main queue only.
    nonisolated(unsafe) private var observation: NSKeyValueObservation?

    /// The latest orientation. Safe to read from any thread.
    var current: OTVideoOrientation { state.withLock { $0 } }

    @MainActor
    func start() {
        guard observation == nil, let scene = Self.activeScene() else { return }
        observation = scene.observe(\.effectiveGeometry, options: [.initial, .new]) { [weak self] scene, _ in
            let orientation = Self.videoOrientation(for: scene.effectiveGeometry.interfaceOrientation)
            self?.state.withLock { $0 = orientation }
        }
    }

    @MainActor
    func stop() {
        observation?.invalidate()
        observation = nil
        state.withLock { $0 = .up }
    }

    /// Maps how the UI is laid out on the portrait display to the rotation the receiver must apply.
    static func videoOrientation(for orientation: UIInterfaceOrientation) -> OTVideoOrientation {
        switch orientation {
        case .portraitUpsideDown: .down
        // ponytail: landscape direction not yet verified on a device; swap .left/.right if the web shows it upside down.
        case .landscapeLeft: .left
        case .landscapeRight: .right
        default: .up
        }
    }

    @MainActor
    private static func activeScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }
}
