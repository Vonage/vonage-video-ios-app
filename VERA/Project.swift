import Foundation
import ProjectDescription
import ProjectDescriptionHelpers

// MARK: - Configuration Reading

/// Reads the app configuration from `Config/app-config.json`.
///
/// - Returns: A dictionary with the parsed JSON configuration.
/// - Important: Crashes with `fatalError` if the file cannot be read or parsed.
/// - SeeAlso: ``isChatEnabled()``
private func readAppConfig() -> [String: Any] {
    let configPath = "./Config/app-config.json"
    guard let configData = FileManager.default.contents(atPath: configPath) else {
        fatalError("Could not read app-config.json")
    }

    do {
        let json = try JSONSerialization.jsonObject(with: configData) as! [String: Any]
        return json
    } catch {
        fatalError("Failed to parse app-config.json: \(error)")
    }
}

/// Returns the boolean value of a feature flag in `app-config.json`.
///
/// - Parameters:
///   - section: The top-level config section, e.g. `"meetingRoomSettings"`.
///   - key: The boolean flag within that section, e.g. `"allowChat"`.
/// - Returns: The flag's boolean value.
/// - Important: Uses force-casts based on the expected config shape; misconfigured JSON will crash.
private func isFeatureEnabled(_ section: String, _ key: String) -> Bool {
    let config = readAppConfig()
    let settings = config[section] as! [String: Any]
    return settings[key] as! Bool
}

/// Returns whether chat is enabled according to `app-config.json`.
///
/// Expects the JSON shape:
/// ```json
/// {
///   "meetingRoomSettings": {
///     "allowChat": true
///   }
/// }
/// ```
///
/// - Returns: `true` if `meetingRoomSettings.allowChat` is `true`, else `false`.
/// - Important: Uses force-casts based on the expected config shape; misconfigured JSON will crash.
private func isChatEnabled() -> Bool {
    isFeatureEnabled("meetingRoomSettings", "allowChat")
}

/// Returns whether archiving is enabled according to `app-config.json`.
///
/// Expects the JSON shape:
/// ```json
/// {
///   "meetingRoomSettings": {
///     "allowArchiving": true
///   }
/// }
/// ```
///
/// - Returns: `true` if `meetingRoomSettings.allowArchiving` is `true`, else `false`.
/// - Important: Uses force-casts based on the expected config shape; misconfigured JSON will crash.
private func isArchivingEnabled() -> Bool {
    isFeatureEnabled("meetingRoomSettings", "allowArchiving")
}

/// Returns whether background effects are enabled according to `app-config.json`.
///
/// Expects the JSON shape:
/// ```json
/// {
///   "videoSettings": {
///     "allowBackgroundEffects": true
///   }
/// }
/// ```
/// - Returns: `true` if `videoSettings.allowBackgroundEffects` is `true`, else `false`.
/// - Important: Uses force-casts based on the expected config shape; misconfigured JSON will crash.
private func areBackgroundEffectsEnabled() -> Bool {
    isFeatureEnabled("videoSettings", "allowBackgroundEffects")
}

/// Returns whether captions is enabled according to `app-config.json`.
///
/// Expects the JSON shape:
/// ```json
/// {
///   "meetingRoomSettings": {
///     "allowCaptions": true
///   }
/// }
/// ```
///
/// - Returns: `true` if `meetingRoomSettings.allowCaptions` is `true`, else `false`.
/// - Important: Uses force-casts based on the expected config shape; misconfigured JSON will crash.
private func areCaptionsEnabled() -> Bool {
    isFeatureEnabled("meetingRoomSettings", "allowCaptions")
}

/// Returns whether emojis/reactions are enabled according to `app-config.json`.
///
/// Expects the JSON shape:
/// ```json
/// {
///   "meetingRoomSettings": {
///     "allowEmojis": true
///   }
/// }
/// ```
///
/// - Returns: `true` if `meetingRoomSettings.allowEmojis` is `true`, else `false`.
/// - Important: Uses force-casts based on the expected config shape; misconfigured JSON will crash.
private func areEmojisEnabled() -> Bool {
    isFeatureEnabled("meetingRoomSettings", "allowEmojis")
}

/// Returns whether the waiting-room Settings feature is enabled according to `app-config.json`.
///
/// Expects the JSON shape:
/// ```json
/// {
///   "waitingRoomSettings": {
///     "allowSettings": true
///   }
/// }
/// ```
///
/// - Returns: `true` if `waitingRoomSettings.allowSettings` is `true`, else `false`.
/// - Important: Uses force-casts based on the expected config shape; misconfigured JSON will crash.
private func areWaitingRoomSettingsEnabled() -> Bool {
    isFeatureEnabled("waitingRoomSettings", "allowSettings")
}

/// Returns whether the in-call (meeting room) Settings feature is enabled according to
/// `app-config.json`.
///
/// Expects the JSON shape:
/// ```json
/// {
///   "meetingRoomSettings": {
///     "allowSettings": true
///   }
/// }
/// ```
///
/// - Returns: `true` if `meetingRoomSettings.allowSettings` is `true`, else `false`.
/// - Important: Uses force-casts based on the expected config shape; misconfigured JSON will crash.
private func areMeetingRoomSettingsEnabled() -> Bool {
    isFeatureEnabled("meetingRoomSettings", "allowSettings")
}

/// Returns whether screen share is enabled according to `app-config.json`.
///
/// Expects the JSON shape:
/// ```json
/// {
///   "meetingRoomSettings": {
///     "allowScreenShare": true
///   }
/// }
/// ```
///
/// - Returns: `true` if `meetingRoomSettings.allowScreenShare` is `true`, else `false`.
/// - Important: Uses force-casts based on the expected config shape; misconfigured JSON will crash.
private func isScreenShareEnabled() -> Bool {
    isFeatureEnabled("meetingRoomSettings", "allowScreenShare")
}

/// Returns whether Settings is enabled according to `app-config.json`.
///
/// Expects the JSON shape:
/// ```json
/// {
///   "audioSettings": {
///     "allowAdvancedNoiseSuppression": true
///   }
/// }
/// ```
///
/// - Returns: `true` if `audioSettings.allowAdvancedNoiseSuppression` is `true`, else `false`.
/// - Important: Uses force-casts based on the expected config shape; misconfigured JSON will crash.
private func isAdvancedNoiseSuppressionEnabled() -> Bool {
    isFeatureEnabled("audioSettings", "allowAdvancedNoiseSuppression")
}

/// Returns whether Audio Diagnostics is enabled according to `app-config.json`.
///
/// Expects the JSON shape:
/// ```json
/// {
///   "audioSettings": {
///     "allowAudioDiagnostics": true
///   }
/// }
/// ```
///
/// - Returns: `true` if `audioSettings.allowAudioDiagnostics` is `true`, else `false`.
/// - Important: Uses force-casts based on the expected config shape; misconfigured JSON will crash.
private func isAudioDiagnosticsEnabled() -> Bool {
    isFeatureEnabled("audioSettings", "allowAudioDiagnostics")
}

/// Returns whether Feedback is enabled according to `app-config.json`.
///
/// Expects the JSON shape:
/// ```json
/// {
///   "meetingRoomSettings": {
///     "allowFeedback": true
///   }
/// }
/// ```
///
/// - Returns: `true` if `meetingRoomSettings.allowFeedback` is `true`, else `false`.
/// - Important: Uses force-casts based on the expected config shape; misconfigured JSON will crash.
private func isFeedbackEnabled() -> Bool {
    isFeatureEnabled("meetingRoomSettings", "allowFeedback")
}

/// Returns whether authentication is enabled according to `app-config.json`.
///
/// Expects the JSON shape:
/// ```json
/// {
///   "authSettings": {
///     "allowAuthentication": true
///   }
/// }
/// ```
///
/// - Returns: `true` if `authSettings.allowAuthentication` is `true`, else `false`.
/// - Note: `authSettings` is optional; a missing section or key means authentication is disabled.
private func isAuthenticationEnabled() -> Bool {
    let authSettings = readAppConfig()["authSettings"] as? [String: Any]
    return authSettings?["allowAuthentication"] as? Bool ?? false
}

/// Returns whether Okta is listed as an identity provider in `app-config.json`.
///
/// Expects the JSON shape:
/// ```json
/// {
///   "authSettings": {
///     "idProviders": ["okta"]
///   }
/// }
/// ```
///
/// - Returns: `true` if `authSettings.idProviders` contains `"okta"`, else `false`.
/// - Note: `authSettings` is optional; a missing section or key means no identity providers.
private func isOktaEnabled() -> Bool {
    let authSettings = readAppConfig()["authSettings"] as? [String: Any]
    let idProviders = authSettings?["idProviders"] as? [String] ?? []
    return idProviders.contains("okta")
}

// MARK: - Dynamic Dependencies

/// Builds target dependencies dynamically based on the chat feature flag.
///
/// Always includes core modules (Core, Vonage, CommonUI, Configuration, CallKit plugin).
/// When chat is enabled, also includes `VERAChat` and `VERAVonageChatPlugin`.
///
/// - Returns: The list of `TargetDependency` for the main app target.
private func createDependencies() -> [TargetDependency] {
    var dependencies: [TargetDependency] = [
        .project(target: "VERACore", path: "VERACore"),
        .project(target: "VERAMeetingRoom", path: "VERAMeetingRoom"),
        .project(target: "VERAVonage", path: "VERAVonage"),
        .project(target: "VERACommonUI", path: "VERACommonUI"),
        .project(target: "VERAConfiguration", path: "VERAConfiguration"),
        .project(target: "VERAVonageCallKitPlugin", path: "VERAVonageCallKitPlugin"),
        .project(target: "VERALogger", path: "VERALogger"),
        .project(target: "VERACocoaLumberjackLogger", path: "VERACocoaLumberjackLogger"),
        // SDK module handles meeting room dependency wiring and all feature modules
        .project(target: "VERAMeetingRoomSDK", path: "VERAMeetingRoomSDK"),
        .project(target: "VERAScreenShare", path: "VERAScreenShare"),
        .project(target: "VERAE2E", path: "VERAE2E"),
    ]

    // The following dependencies are still needed directly by VERAApp
    // for non-meeting-room screens (waiting room, goodbye page).
    // Meeting room features are handled by VERAMeetingRoomSDK at runtime.

    if isArchivingEnabled() {
        dependencies.append(contentsOf: [
            .project(target: "VERAArchiving", path: "VERAArchiving"),
            .project(target: "VERAVonageArchivingPlugin", path: "VERAVonageArchivingPlugin"),
        ])
    }

    if areBackgroundEffectsEnabled() {
        // Transformers SDK is pulled in transitively; don't link it directly here.
        dependencies.append(
            .project(target: "VERABackgroundEffects", path: "VERABackgroundEffects"))
    }

    if areWaitingRoomSettingsEnabled() {
        dependencies.append(contentsOf: [
            .project(target: "VERASettings", path: "VERASettings"),
            .project(target: "VERAVonageSettingsPlugin", path: "VERAVonageSettingsPlugin"),
        ])
    }

    if isScreenShareEnabled() {
        dependencies.append(contentsOf: [
            .project(target: "BroadcastExtension", path: "VERAVonageScreenSharePlugin")
        ])
    }

    if isAdvancedNoiseSuppressionEnabled() {
        dependencies.append(contentsOf: [
            .project(target: "VERAAudioEffects", path: "VERAAudioEffects")
        ])
    }

    if isAudioDiagnosticsEnabled() {
        dependencies.append(contentsOf: [
            .project(target: "VERAAudioDiagnostics", path: "VERAAudioDiagnostics")
        ])
    }

    if isFeedbackEnabled() {
        dependencies.append(contentsOf: [
            .project(target: "VERAFeedback", path: "VERAFeedback")
        ])
    }
    if isOktaEnabled() {
        dependencies.append(contentsOf: [
            .project(target: "VERAOKTA", path: "VERAOKTA")
        ])
    }
    return dependencies
}

// MARK: - Dynamic Build Settings

/// Creates build settings based on the chat feature flag.
///
/// When chat is enabled:
/// - Sets `CHAT_ENABLED=1`
/// - Appends `CHAT_ENABLED` to `SWIFT_ACTIVE_COMPILATION_CONDITIONS`
///
/// This allows conditional compilation in Swift:
/// ```swift
/// #if CHAT_ENABLED
/// // Chat-related code
/// #endif
/// ```
///
/// - Returns: A `Settings` object containing base and configuration-specific settings.
private func createBuildSettings() -> Settings {
    var baseSettings: [String: SettingValue] = baseBuildSettings()

    var flags: [String] = []

    // Note: Chat, Captions, Reactions, and Screen Share compile-time flags
    // have been removed from VERAApp. These features are now handled at runtime
    // by VERAMeetingRoomSDK via the MeetingRoomBuilder API.
    //
    // The following flags remain because VERAApp still uses them directly
    // for non-meeting-room screens (waiting room, goodbye page).

    if isArchivingEnabled() {
        baseSettings["ARCHIVING_ENABLED"] = "1"
        flags.append("ARCHIVING_ENABLED")
        print("Archiving feature enabled in build settings.")
    }

    if areBackgroundEffectsEnabled() {
        baseSettings["BACKGROUND_EFFECTS_ENABLED"] = "1"
        flags.append("BACKGROUND_EFFECTS_ENABLED")
        print("Background effects feature enabled in build settings.")
    }

    if areWaitingRoomSettingsEnabled() {
        baseSettings["SETTINGS_ENABLED"] = "1"
        flags.append("SETTINGS_ENABLED")
        print("Settings feature enabled in build settings.")
    }

    if isAdvancedNoiseSuppressionEnabled() {
        baseSettings["AUDIOEFFECTS_ENABLED"] = "1"
        flags.append("AUDIOEFFECTS_ENABLED")
        print("AudioEffects feature enabled in build settings.")
    }

    if isAudioDiagnosticsEnabled() {
        baseSettings["AUDIODIAGNOSTICS_ENABLED"] = "1"
        flags.append("AUDIODIAGNOSTICS_ENABLED")
        print("AudioDiagnostics feature enabled in build settings.")
    }

    if isFeedbackEnabled() {
        baseSettings["FEEDBACK_ENABLED"] = "1"
        flags.append("FEEDBACK_ENABLED")
        print("Feedback feature enabled in build settings.")
    }

    if isAuthenticationEnabled() {
        baseSettings["AUTHENTICATION_ENABLED"] = "1"
        flags.append("AUTHENTICATION_ENABLED")
        print("Authentication feature enabled in build settings.")
    }

    if isOktaEnabled() {
        baseSettings["OKTA_ENABLED"] = "1"
        flags.append("OKTA_ENABLED")
        print("OKTA identity provider enabled in build settings.")
    }

    if !flags.isEmpty {
        baseSettings["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] = "$(inherited) \(flags.joined(separator: " "))"
    }

    return .settings(
        base: baseSettings,
        configurations: [
            .debug(
                name: "Debug",
                settings: [
                    "CODE_SIGN_STYLE": "Automatic",
                    "CODE_SIGN_IDENTITY": "iPhone Developer",
                ],
                xcconfig: "Config/Signing.xcconfig"
            ),
            .release(
                name: "Release",
                settings: [
                    "CODE_SIGN_STYLE": "Manual",
                    "CODE_SIGN_IDENTITY": "iPhone Distribution",
                    "PROVISIONING_PROFILE_SPECIFIER": "App_Store_VERA",
                ],
                xcconfig: "Config/Signing.xcconfig"
            ),
        ]
    )
}

/// The Tuist project definition for the VERA app and tests.
///
/// - Includes the main `VERA` iOS app target with dynamic dependencies and build settings.
/// - Adds `VERATests` as unit tests targeting the app.
/// - Merges additional Info.plist values via `combinedPlistValues()` from helpers.
///
/// - SeeAlso: ``createDependencies()``, ``createBuildSettings()``, `combinedPlistValues()`
let project = Project(
    name: "VERA",
    options: defaultProjectOptions(),
    // Transformers SDK is resolved via Tuist/Package.swift and reaches the app transitively.
    packages: [],
    settings: defaultProjectSettings(),
    targets: [
        .target(
            name: "VERA",
            destinations: .iOS,
            product: .app,
            bundleId: veraAppBundleID,
            deploymentTargets: iOSDeploymentTarget,
            infoPlist: .extendingDefault(
                with: [
                    "CFBundleName": "VERA",
                    "CFBundleDisplayName": "VERA",
                    "CFBundleDevelopmentRegion": .string(developmentLanguage),
                    "CFBundleLocalizations": .array(supportedLanguages.map { .string($0) }),
                    "LSApplicationCategoryType": "public.app-category.video",
                    "NSCameraUsageDescription":
                        "VERA needs access to your camera to share your video during video calls and meetings.",
                    "NSMicrophoneUsageDescription":
                        "VERA needs access to your microphone to share your audio during video calls and meetings.",
                    "NSScreenCaptureUsageDescription":
                        "VERA needs access to capture your screen when you share it during a meeting.",
                    "UIBackgroundModes": .array(["audio", "voip", "screen-capture"]),
                    "CFBundleShortVersionString": "$(MARKETING_VERSION)",
                    "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
                    "ITSAppUsesNonExemptEncryption": false,
                    "NSCameraReactionEffectGesturesEnabledDefault": false,
                    "CFBundleURLTypes": .array([
                        .dictionary([
                            "CFBundleURLSchemes": .array([.string("vera"), .string("https")])
                        ])
                    ]),
                ].merging(combinedPlistValues()) { _, new in new }),
            sources: ["VERAApp/VERA/App/**"],
            resources: ["VERAApp/VERA/Resources/**"],
            entitlements: "VERAApp/VERA/VERA.entitlements",
            dependencies: createDependencies(),
            settings: createBuildSettings()
        ),
        .target(
            name: "VERATests",
            destinations: .iOS,
            product: .unitTests,
            bundleId: "\(veraAppBundleID)Tests",
            sources: [
                "VERAApp/VERATests/**",
                "VERAApp/BroadcastExtension/ScreenShareVideoCapturer.swift",
            ],
            dependencies: [
                .target(name: "VERA"),
                .project(target: "VERAVonage", path: "VERAVonage"),
            ]
        ),
    ],
    schemes: [
        .scheme(
            name: "VERATests",
            shared: true,
            buildAction: .buildAction(targets: ["VERATests"]),
            testAction: .targets(["VERATests"], configuration: .debug),
            runAction: .runAction(configuration: .debug)
        )
    ]
)
