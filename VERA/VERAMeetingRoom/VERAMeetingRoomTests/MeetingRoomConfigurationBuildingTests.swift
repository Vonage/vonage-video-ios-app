//
//  Created by Vonage on 2/12/26.
//

import Testing
import VERAMeetingRoom

@Suite("DefaultMeetingRoomConfigurationBuilder")
struct DefaultMeetingRoomConfigurationBuilderTests {

    @Test
    func returnsTheBaseConfigurationUnchanged() {
        let base = MeetingRoomConfiguration(
            allowMicrophoneControl: false,
            allowCameraControl: false,
            showParticipantList: false,
            allowPictureInPicture: false,
            allowDeviceSelection: false,
            defaultLayoutMode: .grid
        )

        let result = DefaultMeetingRoomConfigurationBuilder().configuration(from: base)

        #expect(result == base)
    }
}
