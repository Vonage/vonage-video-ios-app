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

    @Test("Restarts that don't overlap each rebuild the hidden subscriber")
    func sequentialRestartsEachRebuild() async throws {
        let factory = RecordingSubscriberFactory()
        let sut = try await makeSUT(factory: factory)
        sut.publisherCaptionsStreamOverride = OTStream()
        await sut.enableCaptions()
        let buildsBeforeRestarts = factory.buildAttempts

        await sut.restartOwnCaptions()
        await sut.restartOwnCaptions()

        #expect(factory.buildAttempts - buildsBeforeRestarts == 2)
        #expect(sut.areCaptionsEnabled)
    }

    @Test("Turning captions back on after turning them off builds the hidden subscriber again")
    func enableAfterDisableBuildsAgain() async throws {
        let factory = RecordingSubscriberFactory()
        let sut = try await makeSUT(factory: factory)
        sut.publisherCaptionsStreamOverride = OTStream()
        await sut.enableCaptions()
        await sut.disableCaptions()
        let buildsBeforeEnablingAgain = factory.buildAttempts

        await sut.enableCaptions()

        #expect(factory.buildAttempts - buildsBeforeEnablingAgain == 1)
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

    // MARK: - Overlapping rebuilds

    @Test("A restart that overlaps another one builds the hidden subscriber only once")
    func overlappingRestartsBuildOnce() async throws {
        let factory = RecordingSubscriberFactory()
        let sut = try await makeSUT(factory: factory)
        sut.publisherCaptionsStreamOverride = OTStream()
        await sut.enableCaptions()
        let buildsBeforeRestarts = factory.buildAttempts

        let gate = SuspensionGate()
        pauseFirstResubscribe(of: sut, on: gate)
        let firstRestart = Task { @MainActor in await sut.restartOwnCaptions() }
        try await gate.waitUntilPaused(timeout: .seconds(2))

        // The second restart arrives while the first is still waiting to resubscribe.
        await sut.restartOwnCaptions()
        gate.resume()
        await firstRestart.value

        #expect(factory.buildAttempts - buildsBeforeRestarts == 1)
    }

    @Test("Turning captions off while a rebuild is waiting stops it from subscribing")
    func disablingCaptionsCancelsPendingRebuild() async throws {
        let factory = RecordingSubscriberFactory()
        let sut = try await makeSUT(factory: factory)
        sut.publisherCaptionsStreamOverride = OTStream()
        await sut.enableCaptions()
        let buildsBeforeRestart = factory.buildAttempts

        let gate = SuspensionGate()
        pauseFirstResubscribe(of: sut, on: gate)
        let restart = Task { @MainActor in await sut.restartOwnCaptions() }
        try await gate.waitUntilPaused(timeout: .seconds(2))

        await sut.disableCaptions()
        gate.resume()
        await restart.value

        #expect(!sut.areCaptionsEnabled)
        #expect(factory.buildAttempts == buildsBeforeRestart)
    }

    @Test("A restart that arrives while captions are being turned off does nothing")
    func restartWhileDisablingDoesNothing() async throws {
        let factory = RecordingSubscriberFactory()
        let sut = try await makeSUT(factory: factory)
        sut.publisherCaptionsStreamOverride = OTStream()
        await sut.enableCaptions()
        let buildsBeforeDisabling = factory.buildAttempts

        let disable = Task { @MainActor in await sut.disableCaptions() }
        await Task.yield()  // lets disableCaptions run up to its first await
        await sut.restartOwnCaptions()
        await disable.value

        #expect(factory.buildAttempts == buildsBeforeDisabling)
        #expect(!sut.areCaptionsEnabled)
    }

    @Test("A rebuild does not subscribe to a stream that was replaced while it waited")
    func rebuildSkipsStreamThatIsNoLongerCurrent() async throws {
        let factory = RecordingSubscriberFactory()
        let sut = try await makeSUT(factory: factory)
        sut.publisherCaptionsStreamOverride = OTStream()
        await sut.enableCaptions()
        let buildsBeforeRestart = factory.buildAttempts

        let gate = SuspensionGate()
        pauseFirstResubscribe(of: sut, on: gate)
        let restart = Task { @MainActor in await sut.restartOwnCaptions() }
        try await gate.waitUntilPaused(timeout: .seconds(2))

        sut.publisherCaptionsStreamOverride = OTStream()
        gate.resume()
        await restart.value

        #expect(factory.buildAttempts == buildsBeforeRestart)
    }

    @Test("Hanging up while a rebuild is waiting stops it from subscribing")
    func disconnectCancelsPendingRebuild() async throws {
        let factory = RecordingSubscriberFactory()
        let sut = try await makeSUT(factory: factory)
        sut.publisherCaptionsStreamOverride = OTStream()
        await sut.enableCaptions()
        let buildsBeforeRestart = factory.buildAttempts

        let gate = SuspensionGate()
        pauseFirstResubscribe(of: sut, on: gate)
        let restart = Task { @MainActor in await sut.restartOwnCaptions() }
        try await gate.waitUntilPaused(timeout: .seconds(2))

        try await sut.disconnect()
        gate.resume()
        await restart.value

        #expect(factory.buildAttempts == buildsBeforeRestart)
    }

    // MARK: - Helpers

    /// Makes the first resubscribe wait on `gate`. Later ones go straight through.
    private func pauseFirstResubscribe(of sut: VonageCall, on gate: SuspensionGate) {
        var isFirst = true
        sut.publisherReplacementSuspension = {
            guard isFirst else { return }
            isFirst = false
            await gate.pause()
        }
    }

    /// Builds a connected `VonageCall` with a session spy that never touches the real,
    /// never truly connected, SDK session. Every subscriber it builds goes through `factory`.
    private func makeSUT(factory: VonageSubscriberFactory = VonageSubscriberFactory()) async throws -> VonageCall {
        let sut = VonageCall(
            roomName: makeMockCredentials().roomName,
            makeSession: { _ in CaptionsSessionSpy() },
            publisher: VonagePublisherSpy(),
            publisherRepository: MockPublisherRepository(),
            statsCollector: MockStatsCollector(),
            subscriberFactory: factory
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

@Suite("Own-captions subscriber setup Tests")
struct OwnCaptionsSubscriberSetupTests {

    @Test("The own-captions subscriber is muted by volume, not by unsubscribing from audio")
    func ownCaptionsSubscriberIsMutedByVolume() {
        let subscriber = OwnCaptionsSubscriberSpy()

        subscriber.configureForOwnCaptions()

        #expect(subscriber.calls.contains(.enableCaptions))
        #expect(subscriber.calls.contains(.audioVolume(0)))
        #expect(subscriber.calls.contains(.videoSubscription(true)))
        // Unsubscribing from audio is what stopped our own captions from arriving.
        #expect(!subscriber.calls.contains(.audioSubscription(false)))
    }
}

/// Records what the own-captions setup does to a subscriber.
private final class OwnCaptionsSubscriberSpy: OwnCaptionsSubscriberConfigurable {
    enum Call: Equatable {
        case enableCaptions
        case audioSubscription(Bool)
        case audioVolume(Double)
        case videoSubscription(Bool)
    }

    private(set) var calls: [Call] = []

    func enableCaptions() { calls.append(.enableCaptions) }
    func enableAudioSubscription(_ enabled: Bool) { calls.append(.audioSubscription(enabled)) }
    func setAudioVolume(_ volume: Double) { calls.append(.audioVolume(volume)) }
    func enableVideoSubscription(_ enabled: Bool) { calls.append(.videoSubscription(enabled)) }
}

/// Counts how many subscribers the call tries to build, and makes each attempt fail, so the
/// tests don't need the SDK to accept a synthetic stream.
private final class RecordingSubscriberFactory: VonageSubscriberFactory {
    private(set) var buildAttempts = 0

    override func makeSubscriber(_ stream: OTStream) throws -> VonageSubscriber {
        buildAttempts += 1
        throw VonageSubscriberFactory.Error.subscriberCreationFailed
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
