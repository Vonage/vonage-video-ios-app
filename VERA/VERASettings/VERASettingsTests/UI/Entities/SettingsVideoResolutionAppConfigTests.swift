//
//  Created by Vonage on VIDSOL-1700.
//

import Testing

@testable import VERASettings

@Suite("SettingsVideoResolution — AppConfig initializer")
struct SettingsVideoResolutionAppConfigTests {

    @Test(
        "Known dimension strings map to the expected case",
        arguments: [
            ("352x288", SettingsVideoResolution.low),
            ("640x480", .medium),
            ("1280x720", .high),
            ("1920x1080", .high1080p),
        ])
    func knownStrings(input: String, expected: SettingsVideoResolution) {
        #expect(SettingsVideoResolution(appConfigString: input) == expected)
    }

    @Test("Unknown string returns nil")
    func unknownStringReturnsNil() {
        #expect(SettingsVideoResolution(appConfigString: "9999x9999") == nil)
    }

    @Test("Empty string returns nil")
    func emptyStringReturnsNil() {
        #expect(SettingsVideoResolution(appConfigString: "") == nil)
    }

    @Test("Schema-valid but iOS-unsupported string returns nil and fallback resolves to .medium")
    func schemaValidButUnsupportedResolutionFallsBackToDefault() {
        // The schema allows any "NxM" string; iOS only supports four values.
        let result = SettingsVideoResolution(appConfigString: "2560x1440") ?? .appConfigFallback
        #expect(result == .medium)
    }
}
