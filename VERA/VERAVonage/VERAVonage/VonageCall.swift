//
//  Created by Vonage on 28/7/25.
//

import Combine
import Foundation
import OpenTok
import VERACore
import VERADomain

/// A concrete implementation of ``CallFacade`` that orchestrates Vonage video calling sessions.
///
/// `VonageCall` serves as the central coordinator for video call management in the VERA application,
/// bridging the Vonage SDK with the application's domain layer. It manages the complete lifecycle
/// of calls: session connection, local publishing, remote subscriptions, media control, and plugin integration.
///
/// ## Overview
///
/// This class implements the Facade pattern to provide a unified interface for video calling.
/// It coordinates:
/// - Session management through ``VonageSession``
/// - Local media publishing through ``VonagePublisher``
/// - Remote participant subscriptions through `VonageSubscriber`
/// - Reactive state observation via Combine publishers
/// - Optional extensibility via the plugin system
@MainActor
public final class VonageCall: CallFacade, AudioMuteControllable, CaptionsTranslationControllable {

    private var cancellables = Set<AnyCancellable>()
    /// Per-subscriber cancellable sets keyed by subscriber ID.
    /// Cancelled individually when a subscriber is removed to prevent stale sinks
    /// from re-adding participants to the repository during cleanup.
    private var subscriberCancellables: [String: Set<AnyCancellable>] = [:]
    private let participantUpdates = ParticipantUpdateQueue()
    /// Stream creation/removal is low-frequency ordered control work, separate from value updates.
    private var subscriberLifecycleTask: Task<Void, Never>?
    private var pluginStartTask: Task<Void, Never>?
    /// Dedicated cancellable set for publisher observation.
    /// Cleared and rebuilt every time the publisher is replaced so stale subscriptions
    /// from the old publisher don't accumulate and cause redundant main-thread work.
    private var publisherCancellables = Set<AnyCancellable>()
    private let _participantsPublisher = CurrentValueSubject<ParticipantsState, Never>(ParticipantsState.empty)

    /// A publisher that emits the current participant state, never fails.
    ///
    /// Provides real-time updates about:
    /// - The local participant (if publishing)
    /// - The list of remote participants (subscribers)
    /// - The ID of the active speaker (if any)
    ///
    /// - Returns: ``ParticipantsState`` updates suitable for UI consumption.
    /// - Note: Emitted on the main thread; safe for UI updates.
    public lazy var participantsPublisher: AnyPublisher<ParticipantsState, Never> =
        _participantsPublisher.eraseToAnyPublisher()

    private var _eventsPublisher = CurrentValueSubject<SessionEvent, Never>(SessionEvent.idle)

    /// A publisher that emits session-level events and errors, never fails.
    ///
    /// Subscribe to capture connection failures, stream errors, and plugin lifecycle issues.
    ///
    /// - Returns: A publisher that emits ``SessionEvent`` values.
    /// - Important: Always subscribe to handle errors surfaced during call operations.
    public lazy var eventsPublisher: AnyPublisher<SessionEvent, Never> = _eventsPublisher.eraseToAnyPublisher()

    private var _statePublisher = CurrentValueSubject<SessionState, Never>(SessionState.initial)

    /// A publisher for local media publishing state (audio/video), never fails.
    ///
    /// Emits when local audio/video publishing toggles change or when muted/unmuted in bulk.
    ///
    /// - Returns: ``SessionState`` reflecting `isPublishingAudio` and `isPublishingVideo`.
    public lazy var statePublisher: AnyPublisher<SessionState, Never> = _statePublisher.eraseToAnyPublisher()

    private var _archivingState = CurrentValueSubject<ArchivingState, Never>(.idle)

    /// A publisher for call recording state, never fails.
    ///
    /// Emits ArchivingState events whenever the call recording state changes.
    ///
    /// - Returns: ``ArchivingState`` of the recording archive.
    public lazy var archivingState: AnyPublisher<ArchivingState, Never> = _archivingState.eraseToAnyPublisher()

    private var _transcriptionState = CurrentValueSubject<ArchivingState, Never>(.idle)

    /// A publisher for the post-call transcription state, never fails.
    ///
    /// Transcription runs as a separate archive, so it is tracked independently
    /// from the recording and can run at the same time.
    ///
    /// - Returns: ``ArchivingState`` of the transcription archive.
    public lazy var transcriptionState: AnyPublisher<ArchivingState, Never> =
        _transcriptionState.eraseToAnyPublisher()

    private var _captionsEnabled = CurrentValueSubject<Bool, Never>(false)

    /// A publisher for tracking captions state, never fails.
    ///
    /// Emits a boolean value whenever the captions have been activated or deactivated.
    ///
    /// - Returns: ``Bool`` reflecting `captionsEnabled`.
    public lazy var captionsEnabled: AnyPublisher<Bool, Never> = _captionsEnabled.eraseToAnyPublisher()

    private var _captionsPublisher = CurrentValueSubject<[CaptionItem], Never>([])

    /// A publisher for the captions list
    ///
    /// Emits a list of caption items whenever the captions state changes.
    ///
    /// - Returns: ``[CaptionItem]`` reflecting `captions` list.
    public lazy var captionsPublisher: AnyPublisher<[CaptionItem], Never> =
        Publishers.CombineLatest(captionsEnabled, _captionsPublisher)
        .map { isEnabled, captions in
            isEnabled ? captions : []
        }
        .eraseToAnyPublisher()

    private let _publisherAudioLevel = CurrentValueSubject<Float, Never>(0)

    /// A publisher that emits the local publisher's real-time audio level in [0.0, 1.0], never fails.
    ///
    /// Relays the smoothed audio level from the active ``VonagePublisher``. The subject is kept in sync
    /// via ``setupPublisherObservation(_:)`` so that publisher replacements during
    /// ``applyPublisherAdvancedSettings(_:)`` are handled transparently.
    public lazy var publisherAudioLevelPublisher: AnyPublisher<Float, Never> =
        _publisherAudioLevel.eraseToAnyPublisher()

    /// Captions cleanup timer to clear captions after a certain period of inactivity.
    private var captionCleanupTimer: Timer?

    // MARK: - Network Stats

    /// Collects publisher and subscriber network stats from the SDK.
    private let statsCollector: StatsCollector

    /// Tracks whether network stats collection is currently active.
    private var isNetworkStatsEnabled = false
    private var isSubscriberExtraStatsEnabled = false
    /// Invalidates subscriber lookups suspended across settings changes or disconnect.
    private var networkStatsGeneration: UInt64 = 0
    private var subscriberExtraStatsGeneration: UInt64 = 0

    /// A publisher that emits aggregated network statistics, never fails.
    ///
    /// Emits ``NetworkMediaStats/empty`` when stats collection is disabled.
    public lazy var networkStatsPublisher: AnyPublisher<NetworkMediaStats, Never> =
        statsCollector.statsPublisher

    /// A unique identifier for this call instance.
    ///
    /// Useful for logging, analytics, and correlating call-related operations.
    public let id = UUID()

    /// The room this call connects to.
    public let roomName: RoomName

    /// The Vonage session wrapper managing the connection and signals.
    ///
    /// Created lazily inside ``connect()`` via ``makeSession``, so it is `nil`
    /// until a connection is initiated.
    public private(set) var session: VonageSession?

    /// Creates a session for the given room, resolving fresh credentials each
    /// time. Injected so the call can (re)acquire its session at connect time.
    private let makeSession: @MainActor (RoomName) async throws -> VonageSession

    /// The publisher for the local participant's audio and video.
    ///
    /// Replaced during ``applyPublisherAdvancedSettings(_:)`` when SDK-level settings change.
    public private(set) var publisher: VonagePublisher

    /// The subscriber for the local participant's captions.
    public var publisherCaptions: VonageSubscriber?

    /// The participant representation of the local publisher, set after publishing.
    public var publisherParticipant: Participant?

    @MainActor private var publisherSettingsOperation: Task<Void, Error>?
    @MainActor private var publisherSettingsOperationID: UUID?

    /// Repository used to recreate the publisher with new settings during ``applyPublisherAdvancedSettings(_:)``.
    private let publisherRepository: PublisherRepository

    private let subscriberFactory: VonageSubscriberFactory

    private let activeSpeakerTracker = ActiveSpeakerTracker()
    private lazy var callStateManager = CallStateManager(
        activeSpeakerTracker: activeSpeakerTracker)

    /// Test seam used to resolve a participant stream without changing the public initializer.
    var participantStreamResolver: ((String) async -> OTStream?)?

    /// Test seam for pausing the replacement after unpublish; production yields to the run loop.
    @MainActor var publisherReplacementSuspension: () async -> Void = { await Task.yield() }

    /// The collection of plugins extending call functionality (e.g., chat, CallKit, recording).
    ///
    /// - SeeAlso: ``assignPlugins(_:)``, `VonageSignalEmitter`, `VonagePluginCallHolder`, `VonageSignalHandler`
    public var plugins: [any VonagePlugin] = []

    private var _callState = CurrentValueSubject<CallState, Never>(CallState.idle)

    /// A publisher that emits the current connection state of the call, never fails.
    ///
    /// Possible states:
    /// - ``CallState/idle``: Not connected
    /// - ``CallState/connecting``: Attempting to connect
    /// - ``CallState/connected``: Active call
    /// - ``CallState/disconnecting``: Tearing down
    /// - ``CallState/disconnected``: Cleaned up
    ///
    /// - Returns: A publisher that emits ``CallState`` values.
    /// - Note: Use to drive connection-related UI.
    public lazy var callState: AnyPublisher<CallState, Never> = _callState.eraseToAnyPublisher()

    /// Initializes a new Vonage call instance.
    ///
    /// - Parameters:
    ///   - roomName: The room this call connects to.
    ///   - makeSession: Resolves fresh credentials and creates the Vonage session for the room at connect time.
    ///   - publisher: Local media publisher for audio/video.
    ///   - publisherRepository: Repository for recreating the publisher during settings changes.
    ///   - networkStatsCollector: Collect info of audio, video and rtc data
    /// - Important: Call ``setup()`` before ``connect()`` to configure handlers and observers.
    public init(
        roomName: RoomName,
        makeSession: @escaping @MainActor (RoomName) async throws -> VonageSession,
        publisher: VonagePublisher,
        publisherRepository: PublisherRepository,
        statsCollector: StatsCollector
    ) {
        self.roomName = roomName
        self.makeSession = makeSession
        self.publisher = publisher
        self.publisherRepository = publisherRepository
        self.statsCollector = statsCollector
        self.subscriberFactory =
            publisher is PictureInPictureVonagePublisher
            ? PictureInPictureVonageSubscriberFactory()
            : VonageSubscriberFactory()
    }

    /// Returns the active session or throws if the call has not connected yet.
    private func requireSession() throws -> VonageSession {
        guard let session else { throw CallError.callNotConnected }
        return session
    }

    /// Initializes observers not tied to the session.
    ///
    /// Session-level handlers are wired in ``connect()`` once the session exists.
    ///
    /// - Important: Call exactly once per instance.
    /// - SeeAlso: ``connect()``
    public func setup() {
        updateMediaState()
        setupActiveSpeakerObservation()
    }

    private func setupSessionHandlers(_ session: VonageSession) {
        session.onNewStream = { [weak self] stream in
            self?.addSubscriber(stream)
        }
        session.onStreamDestroyed = { [weak self] stream in
            self?.removeSubscriber(stream)
        }
        session.onSessionFailure = { [weak self] error in
            self?.sessionDidFail(error)
        }
        session.onSessionDidDisconnect = { [weak self] in
            self?.sessionDidDisconnect()
        }
        session.onSessionDidBeginReconnecting = { [weak self] in
            self?.sessionDidBeginReconnecting()
        }
        session.onSessionDidReconnect = { [weak self] in
            self?.sessionDidReconnect()
        }
        session.onSessionDidConnect = { [weak self] in
            guard let self, self._callState.value == .connecting else { return }
            self.updateCallState(to: .connected)
            self.publishToSession()
            self.pluginStartTask = Task { [weak self] in
                guard let self, !Task.isCancelled, self._callState.value == .connected else { return }
                await self.notifyCallDidStartToPlugins()
            }
        }
        session.onSessionSignal = { [weak self] signal in
            self?.handleSignal(signal)
        }
        session.onArchiveStarted = { [weak self] archiveID, name in
            self?.archiveDidStart(archiveID, kind: ArchiveKind(archiveName: name))
        }
        session.onArchiveStopped = { [weak self] archiveID in
            self?.archiveDidStop(archiveID)
        }
    }

    // MARK: Archiving

    private func archivingSubject(for kind: ArchiveKind) -> CurrentValueSubject<ArchivingState, Never> {
        switch kind {
        case .recording: _archivingState
        case .transcription: _transcriptionState
        }
    }

    private func archiveDidStart(_ archiveID: String, kind: ArchiveKind) {
        archivingSubject(for: kind).value = .archiving(archiveID)

        do {
            let signal = try VonageSignal.archivingState(archiveID, kind: kind)
            handleSignal(signal)
        } catch {
        }
    }

    /// Resets only the archive kind that is tracking the stopped archive,
    /// so stopping a recording never clears a running transcription and vice versa.
    private func archiveDidStop(_ archiveID: String) {
        guard
            let kind = ArchiveKind.allCases.first(where: {
                archivingSubject(for: $0).value == .archiving(archiveID)
            })
        else { return }

        archivingSubject(for: kind).value = .idle

        do {
            let signal = try VonageSignal.idleArchivingState(kind: kind)
            handleSignal(signal)
        } catch {
        }
    }

    private func updateParticipantsState(_ state: ParticipantsState) {
        _participantsPublisher.value = .init(
            localParticipant: publisherParticipant,
            participants: state.participants,
            activeParticipantId: state.activeParticipantId
        )
    }

    private func updateCallState(to newState: CallState) {
        _callState.value = newState
    }

    // MARK: Publisher

    private func publishToSession() {
        publisher.onError = { [weak self] error in
            self?._eventsPublisher.send(.error(error))
        }
        guard !publisher.hasSession else { return }
        do {
            let session = try requireSession()
            publisher.prepareCallbackDelivery()
            try session.publish(publisher: publisher)
            // In PiP mode, read `participant` only after setup(), which swaps in the renderer view.
            // Reading it before would freeze the local tile.
            publisher.setup()
            publisherParticipant = publisher.participant
            setupPublisherObservation(publisher)
        } catch {
            _eventsPublisher.send(.error(error))
        }
    }

    private func setupActiveSpeakerObservation() {
        activeSpeakerTracker.$activeSpeaker
            .removeDuplicates()
            .sink { [weak self] activeSpeaker in
                guard let self else { return }
                let current = self._participantsPublisher.value
                self._participantsPublisher.value = .init(
                    localParticipant: current.localParticipant,
                    participants: current.participants,
                    activeParticipantId: activeSpeaker.participantId)
            }
            .store(in: &cancellables)
    }

    private func setupPublisherObservation(_ publisher: VonagePublisher) {
        publisher.onMuteForced = { [weak self] in
            self?.updateMediaState()
            self?._eventsPublisher.send(.muteForced)
        }

        publisher.$participant
            .sink { [weak self] participant in
                guard let self = self else { return }
                self.publisherParticipant = participant

                let currentState = self._participantsPublisher.value

                let newState = ParticipantsState(
                    localParticipant: participant,
                    participants: currentState.participants,
                    activeParticipantId: currentState.activeParticipantId
                )
                self.updateParticipantsState(newState)
            }
            .store(in: &publisherCancellables)

        publisher.audioLevelPublisher
            .sink { [weak self] level in
                self?._publisherAudioLevel.value = level
            }
            .store(in: &publisherCancellables)
    }

    // MARK: Subscriber

    private func enqueueSubscriberLifecycle(_ operation: @escaping @MainActor () async -> Void) {
        guard _callState.value == .connected || _callState.value == .connecting else { return }
        let predecessor = subscriberLifecycleTask
        subscriberLifecycleTask = Task {
            await predecessor?.value
            guard !Task.isCancelled else { return }
            await operation()
        }
    }

    private func addSubscriber(_ stream: OTStream) {
        enqueueSubscriberLifecycle { [weak self] in
            await self?.doSubscribe(stream)
        }
    }

    @MainActor
    private func doSubscribe(_ stream: OTStream) async {
        guard await callStateManager.getSubscriber(id: stream.streamId) == nil,
            !Task.isCancelled,
            _callState.value == .connected || _callState.value == .connecting
        else { return }
        var createdSubscriber: VonageSubscriber?
        do {
            let vonageSubscriber = try subscriberFactory.makeSubscriber(stream)
            createdSubscriber = vonageSubscriber
            vonageSubscriber.onError = { [weak self] in
                self?.removeSubscriber(stream)
            }
            vonageSubscriber.onCaption = { [weak self] caption in
                self?.appendCaption(caption)
            }

            // Wire network stats delegate if collection is active
            if isNetworkStatsEnabled {
                vonageSubscriber.otSubscriber.networkStatsDelegate = statsCollector
                statsCollector.requestRtcStats(from: vonageSubscriber.otSubscriber)
            }

            await setupSubscriberObservation(vonageSubscriber)
            setupAudioLevelObservation(vonageSubscriber)
            guard !Task.isCancelled else {
                await discardUnregisteredSubscriber(vonageSubscriber)
                return
            }

            try requireSession().subscribe(subscriber: vonageSubscriber)

            let state = await callStateManager.addSubscriber(vonageSubscriber)
            updateParticipantsState(state)

            if areCaptionsEnabled {
                vonageSubscriber.enableCaptions()
            }
            // Late joiners inherit the user's current translation choice.
            vonageSubscriber.setCaptionsTranslationLanguage(captionsTranslationLanguage)
        } catch {
            if let createdSubscriber { await discardUnregisteredSubscriber(createdSubscriber) }
            _eventsPublisher.send(.error(error))
        }
    }

    private func discardUnregisteredSubscriber(_ subscriber: VonageSubscriber) async {
        subscriberCancellables[subscriber.id] = nil
        await participantUpdates.remove(id: subscriber.id)
        statsCollector.removeSubscriber(streamId: subscriber.id)
        subscriber.cleanUp()
    }

    private func setupSubscriberObservation(_ subscriber: VonageSubscriber) async {
        let id = subscriber.id
        // Generation is installed before observing the subject's synchronous initial value.
        // The operation checks it again after awaiting the actor write to reject retired UI state.
        let generation = await participantUpdates.register(id: id) { [weak self] participant, generation in
            guard let self,
                self.participantUpdates.contains(id: id, generation: generation)
            else { return }
            let state = await self.callStateManager.updateParticipant(participant)
            guard self.participantUpdates.contains(id: id, generation: generation), !Task.isCancelled else { return }
            self.updateParticipantsState(state)
        }
        subscriber.$participant
            .sink { [weak self] participant in
                self?.participantUpdates.submit(participant, generation: generation)
            }
            .store(in: &subscriberCancellables[subscriber.id, default: []])
    }

    private func setupAudioLevelObservation(_ subscriber: VonageSubscriber) {
        subscriber.$audioLevel
            .sink { [weak self, weak subscriber] audioLevel in
                guard let self, let subscriber else { return }
                self.activeSpeakerTracker.updatedParticipant(
                    SpeakerInfo(
                        id: subscriber.participant.id,
                        audioLevel: audioLevel,
                        isMicEnabled: subscriber.participant.isMicEnabled))
            }
            .store(in: &subscriberCancellables[subscriber.id, default: []])
    }

    private func removeSubscriber(_ stream: OTStream) {
        enqueueSubscriberLifecycle { [weak self] in
            guard let self = self else { return }
            // Cancel subscriber sinks before cleanup to prevent $participant
            // from re-adding the participant to the repository.
            self.subscriberCancellables[stream.streamId] = nil
            await self.participantUpdates.remove(id: stream.streamId)
            self.statsCollector.removeSubscriber(streamId: stream.streamId)
            let (_, state) = await callStateManager.removeSubscriber(id: stream.streamId)
            // There is no need to do a session unsubscribe if the stream has been destroyed
            self.updateParticipantsState(state)
        }
    }

    // MARK: Session

    /// Initiates the connection to the Vonage session.
    ///
    /// Transitions the call to the connecting state, creates the session for the
    /// current credentials, wires session handlers and plugin channels, then
    /// establishes the connection. On success the local publisher is added and
    /// plugins are notified.
    ///
    /// - Throws: Any error creating the session (e.g. authentication) or connecting.
    /// - SeeAlso: ``disconnect()``
    public func connect() async throws {
        updateCallState(to: .connecting)
        let session: VonageSession
        do {
            session = try await makeSession(roomName)
        } catch {
            updateCallState(to: .disconnected)
            throw error
        }
        self.session = session
        setupSessionHandlers(session)
        wirePluginChannels(session)
        do {
            try session.connect()
        } catch {
            _eventsPublisher.value = .error(error)
        }
    }

    /// Disconnects from the Vonage session and performs complete cleanup.
    ///
    /// Gracefully terminates the call, cleaning up subscribers, publisher, plugins,
    /// and session resources. Updates the call state to ``CallState/disconnected`` upon completion.
    ///
    /// - Throws: ``Error/callNotConnected`` if the call is not currently in ``CallState/connected``.
    /// - Important: Cancels Combine subscriptions and clears plugin assignments as part of teardown.
    @MainActor
    public func disconnect() async throws {
        guard _callState.value == .connected else {
            _eventsPublisher.value = .error(CallError.callNotConnected)
            throw CallError.callNotConnected
        }
        _callState.value = .disconnecting
        // Stop sending media before anything below can suspend; a slow plugin must not keep it live.
        // `statePublisher` is left alone so this is not reported as the user muting.
        publisher.publishAudio = false
        publisher.publishVideo = false
        networkStatsGeneration &+= 1
        subscriberExtraStatsGeneration &+= 1
        isNetworkStatsEnabled = false
        isSubscriberExtraStatsEnabled = false

        do {
            // Join stream control and value writes before removing actor-owned membership.
            let streamControl = subscriberLifecycleTask
            subscriberLifecycleTask = nil
            streamControl?.cancel()
            await streamControl?.value
            subscriberCancellables.removeAll()
            await participantUpdates.stopAll()
            await callStateManager.cleanUpParticipants()
            // Media membership is released before waiting for custom plugin initialization.
            // An initialization that ignores cancellation must finish before its final teardown.
            let pluginStart = pluginStartTask
            pluginStartTask = nil
            pluginStart?.cancel()
            await pluginStart?.value
            await notifyCallDidEndToPlugins()
            unassignPlugins()
            cancellables.forEach { $0.cancel() }
            cancellables.removeAll()
            subscriberCancellables.removeAll()
            publisherCancellables.removeAll()
            stopCaptionCleanup()
            isNetworkStatsEnabled = false
            statsCollector.reset()
            try requireSession().disconnect()
            publisher.cleanUp()
            session?.cleanUp()
            updateCallState(to: .disconnected)
        } catch {
            _eventsPublisher.value = .error(error)
            publisher.cleanUp()
            session?.cleanUp()
            updateCallState(to: .disconnected)
            throw error
        }
    }

    func subscriber(for id: String) async -> VonageSubscriber? {
        await callStateManager.getSubscriber(id: id)
    }

    private func sessionDidFail(_ error: Swift.Error) {
        _eventsPublisher.send(.sessionFailure(error))
    }

    private func sessionDidDisconnect() {
        _eventsPublisher.send(.disconnected)
    }

    private func sessionDidBeginReconnecting() {
        _eventsPublisher.send(.didBeginReconnecting)
    }

    private func sessionDidReconnect() {
        _eventsPublisher.send(.didReconnect)
    }

    // MARK: Audio/Video toggles

    /// A Boolean value indicating whether both local audio and video publishing are disabled.
    ///
    /// Returns `true` if neither audio nor video is currently being published by the local participant.
    /// - Note: Does not reflect hold state; see ``isOnHold``.
    public var isMuted: Bool {
        !publisher.publishAudio && !publisher.publishVideo
    }

    /// Switches the local camera between front and back positions.
    ///
    /// Toggles the camera input source. If currently using the front camera,
    /// it switches to the back camera, and vice versa.
    /// - Note: Does not enable video if currently disabled.
    public func toggleLocalCamera() {
        publisher.cameraPosition = publisher.cameraPosition == .front ? .back : .front
    }

    /// Toggles the local video publishing state.
    ///
    /// Enables video publishing if it's currently disabled, or disables it if enabled.
    /// The updated state is emitted through ``statePublisher``.
    /// - SeeAlso: ``statePublisher``
    public func toggleLocalVideo() {
        guard _callState.value != .disconnecting else { return }
        publisher.publishVideo.toggle()
        updateMediaState()
    }

    /// Toggles the local audio publishing state.
    ///
    /// Enables audio publishing if it's currently disabled, or disables it if enabled.
    /// The updated state is emitted through ``statePublisher``.
    /// - SeeAlso: ``statePublisher``
    public func toggleLocalAudio() {
        guard _callState.value != .disconnecting else { return }
        publisher.publishAudio.toggle()
        updateMediaState()
    }

    private func updateMediaState() {
        _statePublisher.value = SessionState(
            isPublishingAudio: publisher.publishAudio,
            isPublishingVideo: publisher.publishVideo)
    }

    /// A Boolean value indicating whether the call is currently on hold.
    ///
    /// When on hold, local publishing and remote subscriptions are disabled to conserve bandwidth,
    /// but the session connection remains active.
    /// - SeeAlso: ``setOnHold(_:)``, ``muteLocalMedia(_:)``
    public var isOnHold: Bool { publisher.isOnHold }

    /// Sets the hold state of the call.
    ///
    /// - Parameter isOnHold: `true` to put the call on hold, `false` to resume.
    ///
    /// - Important: On hold, no media is sent or received, but the connection remains active.
    /// - SeeAlso: ``isOnHold``, ``muteLocalMedia(_:)``
    public func setOnHold(_ isOnHold: Bool) {
        Task { @MainActor [weak self] in
            guard let self, self._callState.value != .disconnecting,
                self.publisher.isOnHold != isOnHold
            else { return }
            self.publisher.setOnHold(isOnHold)
            self.updateMediaState()
            await self.callStateManager.setOnHold(isOnHold)
        }
    }

    /// Mutes or unmutes both local audio and video simultaneously.
    ///
    /// - Parameter isMuted: When `true`, disables both audio and video; when `false`, enables both.
    /// - Warning: Overrides individual audio/video toggles. Use ``toggleLocalAudio()`` or ``toggleLocalVideo()`` for independent control.
    public func muteLocalMedia(_ isMuted: Bool) {
        Task { @MainActor [weak self] in
            guard let self, self._callState.value != .disconnecting else { return }
            self.publisher.publishAudio = !isMuted
            self.publisher.publishVideo = !isMuted
            self.updateMediaState()
        }
    }

    /// Handles system microphone mute without changing the user's video choice.
    public func muteLocalAudio(_ isMuted: Bool) {
        Task { @MainActor [weak self] in
            guard let self, self._callState.value != .disconnecting else { return }
            self.publisher.setAudioMuted(isMuted)
            self.updateMediaState()
        }
    }

    // MARK: Participant moderation

    public func forceMuteParticipant(id: String) async throws {
        let stream: OTStream?
        if let participantStreamResolver {
            stream = await participantStreamResolver(id)
        } else {
            stream = await callStateManager.getSubscriber(id: id)?.stream
        }

        guard let stream else {
            throw ParticipantForceMuteError.participantNotFound
        }
        try requireSession().forceMute(stream: stream)
    }

    // MARK: Signals

    private var callParams: [String: String] {
        [
            VonageCallParams.username.rawValue: publisher.participant.name,
            VonageCallParams.roomName.rawValue: roomName,
            VonageCallParams.callID.rawValue: id.uuidString,
            VonageCallParams.applicationId.rawValue: session?.applicationId ?? "",
            VonageCallParams.sessionId.rawValue: session?.sessionId ?? "",
            VonageCallParams.token.rawValue: session?.token ?? "",
        ]
    }

    /// Assigns plugins to extend the call's functionality.
    ///
    /// Configures each plugin with necessary dependencies:
    /// - `VonageSignalEmitter`: Receives a signal channel
    /// - `VonagePluginCallHolder`: Receives a call reference
    /// Plugins are automatically started when the call connects and ended when it disconnects.
    ///
    /// - Parameter plugins: Array of plugins conforming to `VonagePlugin`.
    /// - Important: Assign plugins before ``connect()`` to ensure proper initialization.
    /// - SeeAlso: ``plugins``, `VonageSignalEmitter`, `VonagePluginCallHolder`, `VonageSignalHandler`
    public func assignPlugins(_ plugins: [any VonagePlugin]) {
        self.plugins = plugins

        plugins.forEach {
            if let callHolder = $0 as? VonagePluginCallHolder {
                callHolder.call = self
            }
        }
    }

    private func wirePluginChannels(_ session: VonageSession) {
        plugins.forEach {
            if let channelHolder = $0 as? VonageSignalEmitter {
                channelHolder.channel = session
            }
        }
    }

    private func unassignPlugins() {
        plugins.forEach {
            if let channelHolder = $0 as? VonageSignalEmitter {
                channelHolder.channel = nil
            }

            if let callHolder = $0 as? VonagePluginCallHolder {
                callHolder.call = nil
            }
        }

        plugins.removeAll()
    }

    private struct PluginLifecycleResult: Sendable {
        let identifier: String
        let result: Result<Void, Swift.Error>
    }

    /// SDK dictionaries stay on the plugin/UI owner; child tasks transfer checked values only.
    private static func startPlugin(
        _ plugin: any VonagePlugin,
        params: [String: String]
    ) async -> PluginLifecycleResult {
        do {
            try await plugin.callDidStart(params)
            return PluginLifecycleResult(identifier: plugin.pluginIdentifier, result: .success(()))
        } catch {
            return PluginLifecycleResult(identifier: plugin.pluginIdentifier, result: .failure(error))
        }
    }

    private static func endPlugin(_ plugin: any VonagePlugin) async -> PluginLifecycleResult {
        do {
            try await plugin.callDidEnd()
            return PluginLifecycleResult(identifier: plugin.pluginIdentifier, result: .success(()))
        } catch {
            return PluginLifecycleResult(identifier: plugin.pluginIdentifier, result: .failure(error))
        }
    }

    private func notifyCallDidStartToPlugins() async {
        let params = callParams
        await withTaskGroup(of: PluginLifecycleResult.self) { group in
            for plugin in plugins {
                group.addTask { await VonageCall.startPlugin(plugin, params: params) }
            }
            for await outcome in group {
                switch outcome.result {
                case .success:
                    print("✅ Plugin \(outcome.identifier) started successfully")
                case .failure(let error):
                    print("❌ Plugin \(outcome.identifier) failed to start: \(error)")
                    self._eventsPublisher.send(.error(error))
                }
            }
        }
    }

    private func notifyCallDidEndToPlugins() async {
        await withTaskGroup(of: PluginLifecycleResult.self) { group in
            for plugin in plugins {
                group.addTask { await VonageCall.endPlugin(plugin) }
            }
            for await outcome in group {
                switch outcome.result {
                case .success:
                    print("✅ Plugin \(outcome.identifier) ended successfully")
                case .failure(let error):
                    print("❌ Plugin \(outcome.identifier) failed to end: \(error)")
                    self._eventsPublisher.send(.error(error))
                }
            }
        }
    }

    private func handleSignal(_ signal: VonageSignal) {
        plugins.compactMap { $0 as? VonageSignalHandler }
            .forEach { $0.handleSignal(signal) }
    }

    // MARK: Apply Publisher Settings

    /// Applies new publisher settings to the active call by performing a republish cycle.
    ///
    /// Because Vonage SDK settings (resolution, frame rate, codec, audio bitrate,
    /// audio fallback) are immutable on a live ``OTPublisher``, this method:
    ///
    /// 1. Captures the current runtime state (audio/video mute, camera position,
    ///    video transformers, stats delegate, captions).
    /// 2. Unpublishes and cleans up the current publisher.
    /// 3. Recreates the publisher with the new SDK settings via ``PublisherRepository``.
    /// 4. Re-publishes the new publisher to the session.
    /// 5. Restores all captured runtime state.
    ///
    /// - Parameter advancedSettings: The desired publisher configuration. Only the SDK-level
    ///   fields (resolution, frame rate, codec, audio bitrate, audio fallback) are
    ///   used; audio/video publishing, camera position, and transformers are preserved.
    /// Replacements run serially. Cancellation before a replacement starts leaves the current
    /// publisher intact; after unpublish, replacement finishes unless the call has ended.
    /// - Throws: If cancelled before replacement starts, or unpublish/recreation fails.
    @MainActor
    public func applyPublisherAdvancedSettings(_ advancedSettings: PublisherAdvancedSettings) async throws {
        try Task.checkCancellation()
        let previous = publisherSettingsOperation
        let operationID = UUID()
        let operation = Task { @MainActor [weak self] in
            do {
                try await previous?.value
            } catch is CancellationError {
                // Superseded work cancelled before unpublish leaves a valid publisher.
            }
            try Task.checkCancellation()
            guard let self else { return }
            try await self.performPublisherReplacement(advancedSettings)
        }
        publisherSettingsOperation = operation
        publisherSettingsOperationID = operationID
        defer {
            if publisherSettingsOperationID == operationID {
                publisherSettingsOperation = nil
                publisherSettingsOperationID = nil
            }
        }
        try await withTaskCancellationHandler {
            try await operation.value
        } onCancel: {
            operation.cancel()
        }
    }

    @MainActor
    private func performPublisherReplacement(_ advancedSettings: PublisherAdvancedSettings) async throws {
        try Task.checkCancellation()
        guard _callState.value == .connected else { return }

        // 1. Capture current runtime state
        let wasPublishingAudio = publisher.publishAudio
        let wasPublishingVideo = publisher.publishVideo
        let cameraPos = publisher.cameraPosition
        let currentTransformers = publisher.videoTransformers
        let wasStatsEnabled = isNetworkStatsEnabled
        let wasCaptionsEnabled = areCaptionsEnabled
        let publisherName = publisher.participant.name
        let publisherScaleBehavior = publisher.scaleBehavior
        let currentAudioTransformers = publisher.audioTransformers

        // 2. Clean up publisher captions subscriber if it exists
        if let captionsSub = publisherCaptions {
            try? requireSession().unsubscribe(subscriber: captionsSub)
            publisherCaptions = nil
        }

        // 3. Unpublish and clean up the current publisher
        // Cancel publisher observation BEFORE cleanUp() — cleanUp() fires $participant
        // with EmptyView, and if the sink is still active it enqueues an async Task that
        // would later overwrite publisherParticipant with an empty-view participant,
        // blanking the local video tile after the new publisher is already set up.
        publisherCancellables.removeAll()
        try requireSession().unpublish(publisher: publisher)
        publisher.cleanUp()

        // Yield so the run loop can process the unpublish event before OTPublisher init.
        await publisherReplacementSuspension()

        // Once unpublish starts, finish restoring a valid publisher even if the settings task
        // is cancelled. A call that has ended must never create or publish new media.
        guard _callState.value == .connected else { return }

        // 4. Build merged settings: new SDK fields + preserved runtime state
        let mergedSettings = PublisherSettings(
            username: publisherName,
            publishAudio: wasPublishingAudio,
            publishVideo: wasPublishingVideo,
            scaleBehavior: publisherScaleBehavior,
            advancedSettings: .init(
                videoResolution: advancedSettings.videoResolution,
                videoFrameRate: advancedSettings.videoFrameRate,
                preferredVideoCodecs: advancedSettings.preferredVideoCodecs,
                maxAudioBitrate: advancedSettings.maxAudioBitrate,
                videoBitratePreset: advancedSettings.videoBitratePreset,
                maxVideoBitrate: advancedSettings.maxVideoBitrate,
                publisherAudioFallbackEnabled: advancedSettings.publisherAudioFallbackEnabled,
                subscriberAudioFallbackEnabled: advancedSettings.subscriberAudioFallbackEnabled,
                degradationPreference: advancedSettings.degradationPreference,
                opusDtxEnabled: advancedSettings.opusDtxEnabled
            )
        )

        // 5. Recreate the publisher on its UI owner
        try publisherRepository.recreatePublisher(mergedSettings)

        guard let newPublisher = try publisherRepository.getPublisher() as? VonagePublisher else {
            return
        }

        // 6. Replace the publisher reference and re-publish
        self.publisher = newPublisher
        publishToSession()

        // 7. Restore camera position
        newPublisher.cameraPosition = cameraPos

        // 8. Restore video transformers
        if !currentTransformers.isEmpty {
            newPublisher.setVideoTransformers(currentTransformers)
        }

        // 9. Restore audio transformers
        if !currentAudioTransformers.isEmpty {
            newPublisher.setAudioTransformers(currentAudioTransformers)
        }

        // 10. Restore network stats delegate
        if wasStatsEnabled {
            newPublisher.otPublisher.networkStatsDelegate = statsCollector
            statsCollector.requestRtcStats(from: newPublisher.otPublisher)
        }

        // 11. Restore captions
        if wasCaptionsEnabled {
            newPublisher.enableCaptions()
            if let stream = newPublisher.stream {
                subscribeToPublisherCaptions(stream)
            }
        }

        // 12. Update media state
        updateMediaState()

        // 13. Update participants state
        let state = await callStateManager.getCurrentState()
        updateParticipantsState(state)
    }

    /// Applies live-updatable publisher settings to the current publisher without recreating it.
    ///
    /// This is used for settings that Vonage can mutate on the active `OTPublisher`
    /// instance in place during a call.
    @MainActor
    public func updateLivePublisherAdvancedSettings(_ advancedSettings: PublisherAdvancedSettings) async {
        guard _callState.value == .connected else { return }

        if let videoBitratePreset = advancedSettings.videoBitratePreset {
            publisher.otPublisher.videoBitratePreset = videoBitratePreset.otBitratePreset
        }

        if let maxVideoBitrate = advancedSettings.maxVideoBitrate {
            publisher.otPublisher.maxVideoBitrate = maxVideoBitrate
        }

        if let degradationPreference = advancedSettings.degradationPreference {
            publisher.otPublisher.degradationPreference = degradationPreference.otDegradationPreference
        }
    }

    // MARK: Network Stats

    /// Starts collecting network statistics from the SDK.
    ///
    /// Sets the `networkStatsDelegate` on the publisher and all current subscribers.
    /// New subscribers added after this call will also have their delegate set automatically.
    public func enableNetworkStats() {
        guard !isNetworkStatsEnabled,
            _callState.value != .disconnecting, _callState.value != .disconnected
        else { return }
        isNetworkStatsEnabled = true
        networkStatsGeneration &+= 1
        let generation = networkStatsGeneration

        publisher.otPublisher.networkStatsDelegate = statsCollector
        statsCollector.requestRtcStats(from: publisher.otPublisher)

        Task { [weak self] in
            guard let self else { return }
            let subscribers = await self.callStateManager.getAllSubscribers()
            guard self.networkStatsGeneration == generation, self.isNetworkStatsEnabled else { return }
            for subscriber in subscribers {
                subscriber.otSubscriber.networkStatsDelegate = self.statsCollector
                self.statsCollector.requestRtcStats(from: subscriber.otSubscriber)
            }
        }
    }

    /// Requests the extra subscriber-only stats without affecting publisher stats.
    ///
    /// This keeps the shared network stats pipeline alive while selectively
    /// enriching subscriber metrics with RTC stats reports.
    public func enableSubscriberExtraStats() {
        guard !isSubscriberExtraStatsEnabled,
            _callState.value != .disconnecting, _callState.value != .disconnected
        else { return }
        isSubscriberExtraStatsEnabled = true
        subscriberExtraStatsGeneration &+= 1
        let extraGeneration = subscriberExtraStatsGeneration
        let statsGeneration = networkStatsGeneration

        Task { [weak self] in
            guard let self else { return }
            let subscribers = await self.callStateManager.getAllSubscribers()
            guard self.networkStatsGeneration == statsGeneration,
                self.subscriberExtraStatsGeneration == extraGeneration,
                self.isNetworkStatsEnabled, self.isSubscriberExtraStatsEnabled
            else { return }
            for subscriber in subscribers {
                self.statsCollector.requestRtcStats(from: subscriber.otSubscriber)
            }
        }
    }

    /// Stops requesting extra subscriber-only RTC stats.
    ///
    /// The underlying network stats collection remains active so publisher
    /// metrics continue to flow for the Participant Stats UI.
    public func disableSubscriberExtraStats() {
        guard isSubscriberExtraStatsEnabled else { return }
        isSubscriberExtraStatsEnabled = false
        subscriberExtraStatsGeneration &+= 1
    }

    /// Stops collecting network statistics and clears cached data.
    ///
    /// Removes the `networkStatsDelegate` from the publisher and all subscribers,
    /// and resets the collector to emit ``NetworkMediaStats/empty``.
    public func disableNetworkStats() {
        guard isNetworkStatsEnabled else { return }
        isNetworkStatsEnabled = false
        networkStatsGeneration &+= 1
        let generation = networkStatsGeneration

        publisher.otPublisher.networkStatsDelegate = nil
        publisher.otPublisher.rtcStatsReportDelegate = nil
        statsCollector.reset()

        Task { [weak self] in
            guard let self else { return }
            let subscribers = await self.callStateManager.getAllSubscribers()
            guard self.networkStatsGeneration == generation, !self.isNetworkStatsEnabled else { return }
            for subscriber in subscribers {
                subscriber.otSubscriber.networkStatsDelegate = nil
                subscriber.otSubscriber.rtcStatsReportDelegate = nil
            }
        }
    }

    // MARK: Captions

    public var areCaptionsEnabled: Bool { _captionsEnabled.value }

    /// BCP-47 language captions are translated into; `nil` keeps the original language.
    @MainActor public private(set) var captionsTranslationLanguage: String?

    /// Applies the translation language to every remote subscriber, to those that join later, and to
    /// `publisherCaptions`, the subscriber that delivers the local user's own captions.
    @MainActor
    public func setCaptionsTranslationLanguage(_ languageCode: String?) {
        // Stored synchronously on the main actor, so the latest choice is always the stored one.
        captionsTranslationLanguage = languageCode
        Task { @MainActor [weak self] in
            guard let self else { return }
            let subscribers = await self.callStateManager.getAllSubscribers()
            // Read after the await so overlapping updates converge on the newest choice.
            subscribers.forEach { $0.setCaptionsTranslationLanguage(self.captionsTranslationLanguage) }
            self.publisherCaptions?.setCaptionsTranslationLanguage(self.captionsTranslationLanguage)
        }
    }

    @MainActor
    public func enableCaptions() async {
        await callStateManager.enableCaptions()

        if let stream = publisher.stream, publisherCaptions == nil {
            subscribeToPublisherCaptions(stream)
        }
        publisher.enableCaptions()
        _captionsEnabled.value = true

        startCaptionCleanup()
    }

    public func disableCaptions() async {
        await callStateManager.disableCaptions()
        publisher.disableCaptions()
        _captionsEnabled.value = false
        stopCaptionCleanup()
    }

    @MainActor
    private func subscribeToPublisherCaptions(_ stream: OTStream) {
        do {
            let vonageSubscriber = try subscriberFactory.makeSubscriber(stream)
            vonageSubscriber.onError = { [weak self] in
                self?.removeSubscriber(stream)
            }
            vonageSubscriber.setCaptionsTranslationLanguage(captionsTranslationLanguage)

            try requireSession().subscribe(subscriber: vonageSubscriber)

            vonageSubscriber.onConnected = { [weak vonageSubscriber] in
                vonageSubscriber?.enableCaptions()
                vonageSubscriber?.enableAudioSubscription(false)
            }

            vonageSubscriber.onCaption = { [weak self] caption in
                self?.appendCaption(caption, isMe: true)
            }

            publisherCaptions = vonageSubscriber
        } catch {
            _eventsPublisher.send(.error(error))
        }
    }

    private func startCaptionCleanup() {
        stopCaptionCleanup()
        captionCleanupTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.cleanupOldCaptions() }
        }
    }

    private func stopCaptionCleanup() {
        captionCleanupTimer?.invalidate()
        captionCleanupTimer = nil
    }

    private func cleanupOldCaptions() {
        let now = Date()
        let maxCaptionAge: TimeInterval = 5.0

        let value = _captionsPublisher.value
        let filtered = value.filter { now.timeIntervalSince($0.timestamp) < maxCaptionAge }

        if filtered.count != value.count {
            _captionsPublisher.value = filtered
        }
    }

    private func appendCaption(_ caption: VonageCaption, isMe: Bool = false) {
        /// Before appending, any existing caption from the **same speaker** is removed.
        var value = _captionsPublisher.value.filter { $0.id != caption.id ?? "" }
        value.append(
            .init(id: caption.id ?? UUID().uuidString, speakerName: caption.name ?? "", text: caption.text, isMe: isMe))

        if value.count > 5 {
            value = Array(value.suffix(5))
        }

        _captionsPublisher.value = value
    }
}
