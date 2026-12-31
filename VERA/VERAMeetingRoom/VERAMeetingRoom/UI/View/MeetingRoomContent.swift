//
//  Created by Vonage on 23/7/25.
//

import SwiftUI
import VERACommonUI
import VERADomain

struct MeetingRoomContent: View {

    let participants: [UIParticipant]
    let layout: MeetingRoomLayout
    let activeSpeakerId: String?

    init(
        participants: [UIParticipant],
        layout: MeetingRoomLayout,
        activeSpeakerId: String?,
    ) {
        self.participants = participants
        self.layout = layout
        self.activeSpeakerId = activeSpeakerId
    }

    var body: some View {
        if layout == .grid {
            ScreenIdentifierContainer(MeetingRoomAccessibilityID.layoutGrid) {
                AdaptiveGridLayout(
                    participants: participants,
                    activeSpeakerId: activeSpeakerId)
            }
        } else {
            ScreenIdentifierContainer(MeetingRoomAccessibilityID.layoutActiveSpeaker) {
                ActiveSpeakerLayout(
                    participants: participants,
                    activeSpeakerId: activeSpeakerId)
            }
        }
    }
}

#Preview {
    MeetingRoomContent(
        participants: [],
        layout: .grid,
        activeSpeakerId: nil)
}
