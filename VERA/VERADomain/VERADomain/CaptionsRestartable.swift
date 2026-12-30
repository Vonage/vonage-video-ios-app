//
//  Created by Vonage on 22/12/26.
//

import Foundation

/// Restarts the local user's own live captions after the backend restarts the captions
/// job (e.g. after a session migration).
///
/// Separate from ``CallFacade`` so adopting it doesn't require changing `CallFacade` or
/// its test doubles; callers cast their call reference to this protocol.
public protocol CaptionsRestartable: AnyObject {
    /// Rebuilds the hidden subscriber that delivers the local user's own captions.
    /// Does not touch remote subscribers or the publisher. No-ops when captions are
    /// currently disabled.
    func restartOwnCaptions() async
}
