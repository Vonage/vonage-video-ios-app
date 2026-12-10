//
//  Created by Vonage on 14/04/2026.
//

import Foundation
import VERADomain

/// Lightweight configuration for the meeting room module.
///
/// Replaces the full ``AppConfig`` dependency so that ``VERAMeetingRoom``
/// depends only on ``VERADomain`` and ``VERACommonUI`` — not on ``VERAConfiguration``.
///
/// ## Standalone usage
/// ```swift
/// let config = MeetingRoomConfiguration(
///     allowMicrophoneControl: true,
///     allowCameraControl: true,
///     showParticipantList: false
/// )
/// ```
public struct MeetingRoomConfiguration: Equatable, Sendable {

    /// Whether the microphone toggle button is shown in the bottom bar.
    public let allowMicrophoneControl: Bool

    /// Whether the camera toggle button is shown in the bottom bar.
    public let allowCameraControl: Bool

    /// Whether the participant-list button is shown in the bottom bar.
    public let showParticipantList: Bool

    /// Whether Picture-in-Picture is enabled.
    public let allowPictureInPicture: Bool

    /// Whether the audio-output (route) selector button is shown in the top bar.
    public let allowDeviceSelection: Bool

    /// Layout used when entering the meeting room. Users can still switch layout from the bottom bar.
    public let defaultLayoutMode: MeetingRoomLayout

    /// Video resolution a fresh install starts with, as `"WIDTHxHEIGHT"`.
    public let defaultVideoResolution: String

    /// Creates a meeting room configuration.
    ///
    /// - Parameters:
    ///   - allowMicrophoneControl: Show the microphone toggle. Defaults to `true`.
    ///   - allowCameraControl: Show the camera toggle. Defaults to `true`.
    ///   - showParticipantList: Show the participants button. Defaults to `true`.
    ///   - allowPictureInPicture: Enable Picture-in-Picture. Defaults to `true`.
    ///   - allowDeviceSelection: Show the audio-output selector. Defaults to `true`.
    ///   - defaultLayoutMode: Layout used when entering the meeting room. Defaults to `.activeSpeaker`.
    ///   - defaultVideoResolution: Fresh-install video resolution. Defaults to `"640x480"`.
    public init(
        allowMicrophoneControl: Bool = true,
        allowCameraControl: Bool = true,
        showParticipantList: Bool = true,
        allowPictureInPicture: Bool = true,
        allowDeviceSelection: Bool = true,
        defaultLayoutMode: MeetingRoomLayout = .activeSpeaker,
        defaultVideoResolution: String = "640x480"
    ) {
        self.allowMicrophoneControl = allowMicrophoneControl
        self.allowCameraControl = allowCameraControl
        self.showParticipantList = showParticipantList
        self.allowPictureInPicture = allowPictureInPicture
        self.allowDeviceSelection = allowDeviceSelection
        self.defaultLayoutMode = defaultLayoutMode
        self.defaultVideoResolution = defaultVideoResolution
    }
}
