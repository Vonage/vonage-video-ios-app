//
//  Created by Vonage on VIDSOL-1700.
//

import Foundation

// MARK: - AppConfig initializer

extension SettingsVideoResolution {
    /// Fallback for `app-config.json` resolution strings iOS doesn't support.
    ///
    /// The schema allows any `"NxM"` string, not just the four `OTCameraCaptureResolution` values.
    public static let appConfigFallback: SettingsVideoResolution = .medium

    /// Initializes from the `"WIDTHxHEIGHT"` string used in `app-config.json`.
    /// Falls back to ``appConfigFallback`` for unsupported strings.
    public init(appConfigString: String) {
        switch appConfigString {
        case "352x288": self = .low
        case "640x480": self = .medium
        case "1280x720": self = .high
        case "1920x1080": self = .high1080p
        default: self = .appConfigFallback
        }
    }
}
