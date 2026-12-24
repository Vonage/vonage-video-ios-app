//
//  Created by Vonage on 22/12/26.
//

import Foundation

/// A one-shot notice about the captions feature, as opposed to ``CaptionsState``,
/// which is a replayable snapshot.
public enum CaptionsNotice: Equatable, Sendable {
    /// The backend could not restart captions after a session migration. Captions
    /// have been turned off locally.
    case restartFailed
}
