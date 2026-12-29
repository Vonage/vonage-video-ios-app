//
//  Created by Vonage on 2/12/26.
//

/// Builds the `MeetingRoomConfiguration` actually used by the meeting room, starting from the
/// one resolved from `AppConfig`. Injected so the composition root can swap in an E2E-only
/// override without `VERAMeetingRoom` depending on `VERAE2E`.
public protocol MeetingRoomConfigurationBuilding {
    func configuration(from base: MeetingRoomConfiguration) -> MeetingRoomConfiguration
}

/// Default builder for the normal (non-E2E) app flow: returns `base` unchanged.
public struct DefaultMeetingRoomConfigurationBuilder: MeetingRoomConfigurationBuilding {
    public init() {}

    public func configuration(from base: MeetingRoomConfiguration) -> MeetingRoomConfiguration {
        base
    }
}
