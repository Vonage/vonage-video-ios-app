//
//  Created by Vonage on 22/12/26.
//

import Foundation
import VERAVonage

/// The payload of the `captions` signal the backend sends after it restarts the captions
/// job, e.g. after a session migration.
enum CaptionsSignalEvent: String, Decodable {
    case restarted
    case restartFailed
}

extension CaptionsSignalEvent {
    private struct Payload: Decodable {
        let event: CaptionsSignalEvent
    }

    /// Parses a `captions` signal's JSON payload, e.g. `{"event":"restarted"}`.
    ///
    /// - Returns: `nil` when the signal carries a `connectionId` (only the backend sends
    ///   it without one), the data is missing or not valid JSON, or the event is unknown.
    static func parse(_ signal: VonageSignal) -> CaptionsSignalEvent? {
        guard signal.connectionId == nil, let data = signal.data?.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(Payload.self, from: data).event
    }
}
