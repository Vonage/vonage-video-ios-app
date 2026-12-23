//
//  Created by Vonage on 17/3/26.
//

import SwiftUI
import VERADomain

/// A display-ready participant model for use in SwiftUI meeting room views.
///
/// Wraps the domain ``Participant`` and adds UI-only state such as ``isPinned``.
/// This separation keeps pin state out of the domain layer.
public struct UIParticipant: Identifiable, Equatable, Hashable, Sendable {
    /// The underlying domain participant.
    public let participant: Participant
    /// Whether this participant is pinned in the UI.
    public let isPinned: Bool
    /// Whether this participant can be pinned.
    public let canBePinned: Bool
    /// Whether this participant can be pinned or unpinned.
    public var canTogglePinState: Bool { (canBePinned || isPinned) && participant.isRemote }
    /// Toggle the pin state
    public var onTogglePin: (@MainActor @Sendable () -> Void)?
    /// Force-mutes this participant when moderation is available.
    public var onForceMute: (@MainActor @Sendable () -> Void)?

    /// Whether the participant exposes a force-mute action.
    public var canForceMute: Bool { onForceMute != nil }

    public init(
        participant: Participant,
        isPinned: Bool = false,
        canBePinned: Bool = false
    ) {
        self.participant = participant
        self.isPinned = isPinned
        self.canBePinned = canBePinned
    }

    // MARK: - Delegated Properties

    public var id: String { participant.id }
    public var connectionId: String? { participant.connectionId }
    public var name: String { participant.name }
    /// Tile label. Screen-share streams carry the sharer's plain name, so the suffix is
    /// added here, matching VERA Web's `participants.screen`.
    public var displayName: String {
        guard isScreenshare else { return name }
        return String(format: String(localized: "%@'s screen", bundle: .module), name)
    }
    public var isMicEnabled: Bool { participant.isMicEnabled }
    public var isCameraEnabled: Bool { participant.isCameraEnabled }
    @MainActor
    public var view: AnyView { participant.view }
    public var videoDimensions: CGSize { participant.videoDimensions }
    public var isRemote: Bool { participant.isRemote }
    public var creationTime: Date { participant.creationTime }
    public var isScreenshare: Bool { participant.isScreenshare }
    public var containerAspectRatio: Double { participant.containerAspectRatio }
    public var aspectRatio: Double { participant.aspectRatio }
    public var audioLevel: Float { participant.audioLevel }
    public var isProminent: Bool { participant.isScreenshare || isPinned }
    @MainActor
    public var onAppear: (@MainActor () -> Void)? { participant.onAppear }
    @MainActor
    public var onDisappear: (@MainActor () -> Void)? { participant.onDisappear }

    // MARK: - Equatable

    public static func == (lhs: UIParticipant, rhs: UIParticipant) -> Bool {
        lhs.participant == rhs.participant && lhs.isPinned == rhs.isPinned && lhs.canBePinned == rhs.canBePinned
    }

    // MARK: - Hashable

    public func hash(into hasher: inout Hasher) {
        hasher.combine(participant)
        hasher.combine(isPinned)
        hasher.combine(canBePinned)
    }
}
