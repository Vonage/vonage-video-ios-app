//
//  Created by Vonage on VIDSOL-1700.
//

import Foundation
import Testing

@testable import VERAE2E

@Suite("E2EConfiguration — defaultResolutionOverride", .serialized)
struct E2EConfigurationTests {

    @Test("Returns nil when no override is set")
    func noOverrideReturnsNil() {
        UserDefaults.standard.removeObject(forKey: E2EConfiguration.defaultResolutionArgument)

        #expect(E2EConfiguration.defaultResolutionOverride == nil)
    }

    @Test("Returns the value set via UserDefaults (simulating a launch argument)")
    func overrideReturnsConfiguredValue() {
        UserDefaults.standard.set("1280x720", forKey: E2EConfiguration.defaultResolutionArgument)
        defer { UserDefaults.standard.removeObject(forKey: E2EConfiguration.defaultResolutionArgument) }

        #expect(E2EConfiguration.defaultResolutionOverride == "1280x720")
    }

    @Test("Empty override is treated as unset")
    func emptyOverrideReturnsNil() {
        UserDefaults.standard.set("", forKey: E2EConfiguration.defaultResolutionArgument)
        defer { UserDefaults.standard.removeObject(forKey: E2EConfiguration.defaultResolutionArgument) }

        #expect(E2EConfiguration.defaultResolutionOverride == nil)
    }
}
