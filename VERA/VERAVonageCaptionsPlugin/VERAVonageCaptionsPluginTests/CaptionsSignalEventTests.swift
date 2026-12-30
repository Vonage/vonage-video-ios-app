//
//  Created by Vonage on 22/12/26.
//

import Foundation
import Testing
import VERAVonage

@testable import VERAVonageCaptionsPlugin

@Suite("CaptionsSignalEvent Tests")
struct CaptionsSignalEventTests {

    @Test("Parses a restarted event from the backend")
    func parsesRestarted() {
        let signal = VonageSignal(type: "captions", data: #"{"event":"restarted"}"#, connectionId: nil)

        #expect(CaptionsSignalEvent.parse(signal) == .restarted)
    }

    @Test("Parses a restartFailed event from the backend")
    func parsesRestartFailed() {
        let signal = VonageSignal(type: "captions", data: #"{"event":"restartFailed"}"#, connectionId: nil)

        #expect(CaptionsSignalEvent.parse(signal) == .restartFailed)
    }

    @Test("Ignores a signal carrying a connectionId, since it is not from the backend")
    func ignoresSignalWithConnectionId() {
        let signal = VonageSignal(
            type: "captions", data: #"{"event":"restarted"}"#, connectionId: "some-connection-id")

        #expect(CaptionsSignalEvent.parse(signal) == nil)
    }

    @Test("Ignores invalid JSON")
    func ignoresInvalidJSON() {
        let signal = VonageSignal(type: "captions", data: "not json", connectionId: nil)

        #expect(CaptionsSignalEvent.parse(signal) == nil)
    }

    @Test("Ignores an unknown event")
    func ignoresUnknownEvent() {
        let signal = VonageSignal(type: "captions", data: #"{"event":"somethingElse"}"#, connectionId: nil)

        #expect(CaptionsSignalEvent.parse(signal) == nil)
    }

    @Test("Ignores missing data")
    func ignoresMissingData() {
        let signal = VonageSignal(type: "captions", data: nil, connectionId: nil)

        #expect(CaptionsSignalEvent.parse(signal) == nil)
    }
}
