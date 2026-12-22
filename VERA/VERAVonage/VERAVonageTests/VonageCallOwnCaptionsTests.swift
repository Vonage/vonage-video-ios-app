//
//  Created by Vonage on 22/12/26.
//
import Foundation
import OpenTok
import Testing
import VERADomain
import VERATestHelpers

@testable import VERAVonage

@Suite("VonageCall own captions restart Tests")
@MainActor
struct VonageCallOwnCaptionsTests {

    @Test("Enabling captions attempts to rebuild the hidden subscriber from the publisher stream")
    func enableCaptionsAttemptsToBuildHiddenSubscriber() async throws {
        let sut = try await makeSUT()
        sut.publisherCaptionsStreamOverride = OTStream()

        await sut.enableCaptions()

        #expect(sut.areCaptionsEnabled)
        #expect(await didAttemptToBuildHiddenSubscriber(sut))
    }

    @Test("Enabling captions with no publisher stream does not attempt to build it")
    func enableCaptionsWithNoStreamDoesNotAttempt() async throws {
        let sut = try await makeSUT()

        await sut.enableCaptions()

        #expect(sut.areCaptionsEnabled)
        #expect(sut.publisherCaptions == nil)
        #expect(await !didAttemptToBuildHiddenSubscriber(sut))
    }

    @Test("restartOwnCaptions attempts to rebuild the hidden subscriber when captions are on")
    func restartAttemptsToBuildHiddenSubscriberWhenEnabled() async throws {
        let sut = try await makeSUT()
        // Turns captions on without a stream yet, so the only possible build attempt
        // below comes from restartOwnCaptions itself, not from this enableCaptions call.
        await sut.enableCaptions()
        sut.publisherCaptionsStreamOverride = OTStream()

        await sut.restartOwnCaptions()

        #expect(sut.areCaptionsEnabled)
        #expect(await didAttemptToBuildHiddenSubscriber(sut))
    }

    @Test("Consecutive restarts do not crash and keep captions enabled")
    func consecutiveRestartsDoNotCrash() async throws {
        let sut = try await makeSUT()
        sut.publisherCaptionsStreamOverride = OTStream()
        await sut.enableCaptions()

        await sut.restartOwnCaptions()
        await sut.restartOwnCaptions()

        #expect(sut.areCaptionsEnabled)
    }

    @Test("restartOwnCaptions with captions off is a no-op")
    func restartWithCaptionsOffDoesNothing() async throws {
        // A stream override is set so only the disabled-captions guard can stop a
        // rebuild attempt; a skipped guard would surface as an attempt below.
        let sut = try await makeSUT()
        sut.publisherCaptionsStreamOverride = OTStream()
        let session = try #require(sut.session as? CaptionsSessionSpy)

        #expect(!sut.areCaptionsEnabled)
        #expect(sut.publisherCaptions == nil)

        await sut.restartOwnCaptions()

        #expect(sut.publisherCaptions == nil)
        #expect(!sut.areCaptionsEnabled)
        #expect(session.subscribedSubscribers.isEmpty)
        #expect(await !didAttemptToBuildHiddenSubscriber(sut))
    }

    // MARK: - Helpers

    /// Builds a connected `VonageCall` with a session spy that never touches the real,
    /// never truly connected, SDK session.
    private func makeSUT() async throws -> VonageCall {
        let sut = VonageCall(
            roomName: makeMockCredentials().roomName,
            makeSession: { _ in CaptionsSessionSpy() },
            publisher: VonagePublisherSpy(),
            publisherRepository: MockPublisherRepository(),
            statsCollector: MockStatsCollector()
        )
        sut.setup()
        try await sut.connect()
        return sut
    }

    /// `true` once a rebuild of the hidden own-captions subscriber was attempted: either it
    /// succeeded (`publisherCaptions` set) or the SDK rejected the bare `OTStream()` this
    /// suite uses, surfacing as an error event. Either way, the call site ran.
    private func didAttemptToBuildHiddenSubscriber(_ sut: VonageCall) async -> Bool {
        if sut.publisherCaptions != nil { return true }
        let event = await sut.eventsPublisher.values.first { _ in true }
        if case .error = event { return true }
        return false
    }
}

/// A session spy that never touches the real, never truly connected, SDK session.
private final class CaptionsSessionSpy: VonageSessionSpy {
    private(set) var subscribedSubscribers: [VonageSubscriber] = []
    private(set) var unsubscribedSubscribers: [VonageSubscriber] = []

    override func subscribe(subscriber: VonageSubscriber) throws {
        subscribedSubscribers.append(subscriber)
    }

    override func unsubscribe(subscriber: VonageSubscriber) throws {
        unsubscribedSubscribers.append(subscriber)
    }
}
