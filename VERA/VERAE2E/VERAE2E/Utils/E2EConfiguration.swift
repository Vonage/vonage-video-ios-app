//
//  Created by Vonage on 7/6/26.
//

import Foundation
import VERADomain

public enum E2EConfiguration {
    public static let enabledArgument = "VERA_E2E_MOCKS"
    public static let failEndpointArgument = "VERA_E2E_FAIL_ENDPOINT"
    public static let failStatusArgument = "VERA_E2E_FAIL_STATUS"
    public static let scenarioArgument = "VERA_E2E_SCENARIO"
    public static let forceMuteScenarioArgument = "VERA_E2E_FORCE_MUTE_SCENARIO"
    public static let defaultResolutionArgument = "VERA_E2E_DEFAULT_RESOLUTION"
    public static let defaultLayoutArgument = "VERA_E2E_DEFAULT_LAYOUT"

    public static var isEnabled: Bool {
        launchValue(for: enabledArgument) == "1"
    }

    /// Overrides `meetingRoomSettings.defaultLayoutMode` from `app-config.json` for a flow that
    /// sets `VERA_E2E_DEFAULT_LAYOUT`. Returns `nil` when the argument isn't present, so callers
    /// fall back to whatever app-config.json already resolved.
    public static var defaultLayoutOverride: MeetingRoomLayout? {
        switch launchValue(for: defaultLayoutArgument) {
        case "grid": .grid
        case "activeSpeaker": .activeSpeaker
        default: nil
        }
    }

    public static var scenario: any E2ETestScenario {
        E2ETestScenarioRegistry.scenario(named: scenarioName)
    }

    static var scenarioName: String {
        if let name = launchValue(for: scenarioArgument) {
            return name
        }

        if launchValue(for: forceMuteScenarioArgument) == "1" {
            return ForceMuteE2EScenarios.forceMute.name
        }

        return E2ETestScenarioRegistry.defaultScenarioName
    }

    /// Overrides `AppConfig.videoSettings.defaultResolution` for E2E flows (raw `"WIDTHxHEIGHT"`).
    public static var defaultResolutionOverride: String? {
        launchValue(for: defaultResolutionArgument)
    }

    static var failedEndpoint: E2EEndpoint? {
        launchValue(for: failEndpointArgument).flatMap(E2EEndpoint.init(rawValue:))
    }

    static var failedStatusCode: Int {
        launchValue(for: failStatusArgument).flatMap(Int.init) ?? 500
    }

    private static func launchValue(for key: String) -> String? {
        if let value = ProcessInfo.processInfo.environment[key], !value.isEmpty {
            return value
        }

        if let value = UserDefaults.standard.string(forKey: key), !value.isEmpty {
            return value
        }

        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-\(key)"),
            arguments.indices.contains(arguments.index(after: index))
        else {
            return nil
        }

        return arguments[arguments.index(after: index)]
    }
}
