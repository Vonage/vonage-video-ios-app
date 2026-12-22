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

    @Test("Enabling captions for the first time builds the hidden own-captions subscriber")
    func firstActivationBuildsHiddenSubscriber() async throws {
        guard let sut = try await makeSUTWithCaptionsStream() else { return }

        await sut.enableCaptions()

        #expect(sut.publisherCaptions != nil)
        #expect(sut.areCaptionsEnabled)
    }

    @Test("Re-enabling after turning captions off rebuilds the hidden subscriber")
    func reEnableAfterDisablingRebuildsSubscriber() async throws {
        guard let sut = try await makeSUTWithCaptionsStream() else { return }

        await sut.enableCaptions()
        let firstSubscriber = try #require(sut.publisherCaptions)

        await sut.disableCaptions()
        #expect(!sut.areCaptionsEnabled)

        await sut.enableCaptions()
        let secondSubscriber = try #require(sut.publisherCaptions)

        #expect(secondSubscriber !== firstSubscriber)
        #expect(sut.areCaptionsEnabled)
    }

    @Test("restartOwnCaptions replaces the hidden subscriber, keeping captions enabled")
    func restartReplacesHiddenSubscriber() async throws {
        guard let sut = try await makeSUTWithCaptionsStream() else { return }

        await sut.enableCaptions()
        let firstSubscriber = try #require(sut.publisherCaptions)

        await sut.restartOwnCaptions()
        let secondSubscriber = try #require(sut.publisherCaptions)

        #expect(secondSubscriber !== firstSubscriber)
        #expect(sut.areCaptionsEnabled)
    }

    @Test("Consecutive restarts keep replacing the hidden subscriber without crashing")
    func consecutiveRestartsReplaceSubscriberEachTime() async throws {
        guard let sut = try await makeSUTWithCaptionsStream() else { return }

        await sut.enableCaptions()
        let firstSubscriber = try #require(sut.publisherCaptions)

        await sut.restartOwnCaptions()
        let secondSubscriber = try #require(sut.publisherCaptions)
        #expect(secondSubscriber !== firstSubscriber)

        await sut.restartOwnCaptions()
        let thirdSubscriber = try #require(sut.publisherCaptions)
        #expect(thirdSubscriber !== secondSubscriber)

        #expect(sut.areCaptionsEnabled)
    }

    @Test("restartOwnCaptions with captions off is a no-op")
    func restartWithCaptionsOffDoesNothing() async throws {
        // A stream override is set so only the disabled-captions guard can stop a
        // rebuild attempt; a skipped guard would surface as an error event below.
        let sut = try await makeSUT()
        sut.publisherCaptionsStreamOverride = OTStream()
        let session = try #require(sut.session as? CaptionsSessionSpy)

        #expect(!sut.areCaptionsEnabled)
        #expect(sut.publisherCaptions == nil)

        await sut.restartOwnCaptions()

        #expect(sut.publisherCaptions == nil)
        #expect(!sut.areCaptionsEnabled)
        #expect(session.subscribedSubscribers.isEmpty)
        let event = await sut.eventsPublisher.values.first { _ in true }
        if case .idle = event {
        } else {
            Issue.record("Expected no error event, got: \(String(describing: event))")
        }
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

    /// Adds a captions stream override on top of ``makeSUT()``. Returns `nil` to skip the
    /// test when the sandbox can't create a real `OTSubscriber`, per repo convention.
    private func makeSUTWithCaptionsStream() async throws -> VonageCall? {
        let stream = OTStream()
        guard (try? VonageSubscriberFactory().makeSubscriber(stream)) != nil else { return nil }

        let sut = try await makeSUT()
        sut.publisherCaptionsStreamOverride = stream
        return sut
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
