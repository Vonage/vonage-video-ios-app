//
//  Created by Vonage on 1/12/26.
//

import VERAMeetingRoom

/// Applies an E2E-only override of `defaultLayoutMode` on top of the app's base
/// `MeetingRoomConfiguration`. Safe to call unconditionally: it returns `base` unchanged
/// when E2E mode is off or no `VERA_E2E_DEFAULT_LAYOUT` argument was provided.
public enum E2EMeetingRoomConfigurationBuilder {
    public static func configuration(from base: MeetingRoomConfiguration) -> MeetingRoomConfiguration {
        guard E2EConfiguration.isEnabled, let layout = E2EConfiguration.defaultLayoutOverride else {
            return base
        }

        return MeetingRoomConfiguration(
            allowMicrophoneControl: base.allowMicrophoneControl,
            allowCameraControl: base.allowCameraControl,
            showParticipantList: base.showParticipantList,
            allowPictureInPicture: base.allowPictureInPicture,
            allowDeviceSelection: base.allowDeviceSelection,
            defaultLayoutMode: layout
        )
    }
}
