//
//  Created by Vonage on VIDSOL-1700.
//

import Foundation

// MARK: - AppConfig initializer

extension SettingsVideoResolution {
    /// Fallback used when `app-config.json` contains a resolution string that iOS
    /// does not support.
    ///
    /// The shared schema (`app-config.schema.json`) defines `defaultResolution` as a
    /// free-form `"\d+x\d+"` pattern — not an enum — so any `NxM` string is schema-valid.
    /// iOS only supports four values; anything else falls back to this value
    /// via `init(appConfigString:)`.
    public static let appConfigFallback: SettingsVideoResolution = .medium

    /// Initializes from the `"WIDTHxHEIGHT"` string used in `app-config.json`.
    ///
    /// Falls back to ``appConfigFallback`` for strings that do not map to a supported
    /// iOS capture resolution.
    ///
    ///     SettingsVideoResolution(appConfigString: "640x480")   // .medium
    ///     SettingsVideoResolution(appConfigString: "1280x720")  // .high
    ///     SettingsVideoResolution(appConfigString: "2560x1440") // .appConfigFallback (.medium)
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
