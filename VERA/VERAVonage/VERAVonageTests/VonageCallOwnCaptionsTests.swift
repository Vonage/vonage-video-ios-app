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

    @Test("Enabling captions yields the run loop before resubscribing, after any pending unsubscribe")
    func enableCaptionsYieldsBeforeResubscribing() async throws {
        let sut = try await makeSUT()
        sut.publisherCaptionsStreamOverride = OTStream()
        let gate = SuspensionGate()
        sut.publisherReplacementSuspension = { await gate.pause() }

        let task = Task { @MainActor in
            await sut.enableCaptions()
        }
        try await gate.waitUntilPaused(timeout: .seconds(2))

        // Paused right before resubscribing: enableCaptions hasn't finished yet.
        #expect(!sut.areCaptionsEnabled)
        #expect(await !didAttemptToBuildHiddenSubscriber(sut))

        gate.resume()
        await task.value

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
        // No stream yet: only restartOwnCaptions below can trigger a build attempt.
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
        // A stream override is set so only the disabled-captions guard can stop this.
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

    /// `true` if the rebuild ran: either it succeeded, or it failed with an error event.
    private func didAttemptToBuildHiddenSubscriber(_ sut: VonageCall) async -> Bool {
        if sut.publisherCaptions != nil { return true }
        let event = await sut.eventsPublisher.values.first { _ in true }
        if case .error = event { return true }
        return false
    }
}

private struct GateTimeoutError: Error, CustomStringConvertible {
    var description: String { "SuspensionGate timed out waiting to be paused" }
}

/// Pauses an `async` call at a checkpoint until resumed, to observe state mid-flight.
private final class SuspensionGate {
    private var paused = false
    private var continuation: CheckedContinuation<Void, Never>?
    private var waiter: CheckedContinuation<Void, Never>?

    func pause() async {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            paused = true
            waiter?.resume()
            waiter = nil
        }
    }

    /// Throws instead of hanging if `pause()` is never reached.
    func waitUntilPaused(timeout: Duration) async throws {
        if paused { return }
        let timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            self?.waiter?.resume()
            self?.waiter = nil
        }
        await withCheckedContinuation { waiter = $0 }
        timeoutTask.cancel()
        if !paused { throw GateTimeoutError() }
    }

    func resume() {
        continuation?.resume()
        continuation = nil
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
