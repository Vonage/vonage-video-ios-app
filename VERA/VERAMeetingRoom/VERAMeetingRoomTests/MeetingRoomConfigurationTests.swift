//
//  Created by Vonage on 2/12/26.
//

import Testing
import VERADomain
import VERAMeetingRoom

@Suite("MeetingRoomConfiguration")
struct MeetingRoomConfigurationTests {

    @Test
    func defaultLayoutModeDefaultsToActiveSpeakerWhenNotSpecified() {
        let configuration = MeetingRoomConfiguration()

        #expect(configuration.defaultLayoutMode == .activeSpeaker)
    }

    @Test
    func configurationsThatOnlyDifferByDefaultLayoutModeAreNotEqual() {
        let activeSpeaker = MeetingRoomConfiguration(defaultLayoutMode: .activeSpeaker)
        let grid = MeetingRoomConfiguration(defaultLayoutMode: .grid)

        #expect(activeSpeaker != grid)
    }

    @Test
    func configurationsWithTheSameDefaultLayoutModeAreEqual() {
        let first = MeetingRoomConfiguration(defaultLayoutMode: .grid)
        let second = MeetingRoomConfiguration(defaultLayoutMode: .grid)

        #expect(first == second)
    }
}
