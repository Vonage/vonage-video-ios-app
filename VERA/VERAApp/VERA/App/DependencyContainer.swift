//
//  Created by Vonage on 16/7/25.
//

import AVFoundation
import Foundation
import VERACommonUI
import VERAConfiguration
import VERACore
import VERADomain
import VERAE2E
import VERAMeetingRoom
import VERAMeetingRoomSDK
import VERAVonage
import VERAVonageCallKitPlugin

#if ARCHIVING_ENABLED
    import VERAArchiving
    import VERAVonageArchivingPlugin
#endif

#if BACKGROUND_EFFECTS_ENABLED
    import VERABackgroundEffects
#endif

#if SETTINGS_ENABLED
    import VERASettings
    import VERAVonageSettingsPlugin
#endif

#if AUDIOEFFECTS_ENABLED
    import VERAAudioEffects
#endif

#if AUDIODIAGNOSTICS_ENABLED
    import VERAAudioDiagnostics
#endif

#if OKTA_ENABLED
    import VERAOKTA
#endif

@MainActor
final class DependencyContainer {

    private lazy var baseHttpClient: HTTPClient = AppHTTPClientProvider(
        isE2EEnabled: E2EConfiguration.isEnabled
    )()

    var onUnauthorized: (@MainActor @Sendable () -> Void)?

    #if OKTA_ENABLED
        lazy var authManager: any OKTAAuthenticating = {
            if E2EConfiguration.isEnabled {
                return E2EAuthStateManager()
            }
            let okta = OktaAuthManager()
            okta.restoreSession()
            return okta
        }()

        lazy var httpClient: HTTPClient = {
            let inner: any HTTPClient =
                E2EConfiguration.isEnabled
                ? baseHttpClient
                : TokenInjectingHTTPClient(
                    wrapped: baseHttpClient,
                    tokenProvider: OktaTokenProvider(authManager: authManager)
                )
            #if AUTHENTICATION_ENABLED
                return UnauthorizedHandlingHTTPClient(wrapped: inner) { [weak self] in
                    guard let self else { return }
                    await MainActor.run { self.onUnauthorized?() }
                }
            #else
                return inner
            #endif
        }()
    #else
        var httpClient: HTTPClient { baseHttpClient }
    #endif

    init() {}

    lazy var baseURL: URL = EnvironmentConstants.baseURL

    lazy var jsonDecoder = JSONDecoder()

    let sessionKeyHolder = DefaultSessionKeyHolder()

    lazy var userDefaults = UserDefaults(suiteName: EnvironmentConstants.veraAppGroupIdentifier) ?? .standard

    lazy var publisherFactory: any PublisherFactory = {
        let camera = DefaultCheckCameraAuthorizationStatusUseCase()
        let microphone = DefaultCheckMicrophoneAuthorizationStatusUseCase()
        return appConfig.meetingRoomSettings.allowPictureInPicture
            ? PictureInPictureVonagePublisherFactory(
                checkCameraAuthorizationStatusUseCase: camera,
                checkMicrophoneAuthorizationStatusUseCase: microphone)
            : VonagePublisherFactory(
                checkCameraAuthorizationStatusUseCase: camera,
                checkMicrophoneAuthorizationStatusUseCase: microphone)
    }()

    lazy var appConfig = AppConfig()

    /// E2E override when enabled, pass-through otherwise.
    lazy var meetingRoomConfigurationBuilder: any MeetingRoomConfigurationBuilding =
        E2EConfiguration.isEnabled
        ? E2EMeetingRoomConfigurationBuilder()
        : DefaultMeetingRoomConfigurationBuilder()

    lazy var cameraDevicesRepository: any CameraDevicesRepository = {
        let repository = VonageCameraDevicesRepository(publisherRepository: publisherRepository)
        repository.loadCameraDevices()
        return repository
    }()

    lazy var publisherRepository: any PublisherRepository = {
        DefaultPublisherRepository(publisherFactory: publisherFactory)
    }()

    lazy var cameraPreviewProviderRepository: any CameraPreviewProviderRepository = {
        #if SETTINGS_ENABLED
            let adapter = publisherAdvancedSettingsAdapter
            return DefaultCameraPreviewProviderRepository(
                publisherFactory: publisherFactory,
                advancedSettingsProvider: { adapter.get() }
            )
        #else
            return DefaultCameraPreviewProviderRepository(publisherFactory: publisherFactory)
        #endif
    }()

    #if SETTINGS_ENABLED
        lazy var publisherAdvancedSettingsAdapter: PublisherAdvancedSettingsAdapter = {
            let adapter = PublisherAdvancedSettingsAdapter()
            adapter.onChange = { [weak self] in
                self?.cameraPreviewProviderRepository.resetPublisher()
            }
            adapter.setup(with: settingsRepository.preferencesPublisher)
            return adapter
        }()
    #endif

    lazy var userRepository: any UserRepository = {
        UserDefaultsUserRepository(userDefaults: userDefaults)
    }()

    lazy var landingPageFactory = LandingPageFactory()

    lazy var advancedSettingsUseCase: any PublisherAdvancedSettingsUseCase = {
        #if SETTINGS_ENABLED
            return DefaultAdvancedSettingsUseCase(publisherSettingsRepository: settingsRepository)
        #else
            return NullAdvancedSettingsUseCase()
        #endif
    }()

    lazy var waitingRoomFactory = WaitingRoomFactory(
        cameraPreviewProviderRepository: cameraPreviewProviderRepository,
        cameraDevicesRepository: cameraDevicesRepository,
        userRepository: userRepository,
        advancedSettingsUseCase: advancedSettingsUseCase)

    lazy var goodByePageFactory = GoodByePageFactory(userRepository: userRepository)

    #if AUDIODIAGNOSTICS_ENABLED
        @MainActor
        lazy var speakerTestService: SpeakerTestService = DefaultSpeakerTestService()

        @MainActor
        lazy var audioDiagnosticsFactory = AudioDiagnosticsFactory(speakerTestService: speakerTestService)
    #endif

    var isCallKitSupported: Bool {
        #if targetEnvironment(simulator)
            false
        #else
            true
        #endif
    }

    /// Computes the set of enabled meeting room features from the app configuration.
    ///
    /// Replaces compile-time `#if FEATURE_ENABLED` flags for meeting room features
    /// with runtime configuration read from ``AppConfig``.
    var meetingRoomEnabledFeatures: Set<MeetingRoomFeature> {
        var features: Set<MeetingRoomFeature> = []
        if appConfig.meetingRoomSettings.allowChat { features.insert(.chat) }
        if appConfig.meetingRoomSettings.allowArchiving { features.insert(.archiving) }
        if appConfig.meetingRoomSettings.allowPostCallTranscription { features.insert(.postCallTranscription) }
        if appConfig.meetingRoomSettings.allowCaptions { features.insert(.captions) }
        if appConfig.meetingRoomSettings.allowCaptionTranslation { features.insert(.captionsTranslation) }
        if appConfig.meetingRoomSettings.allowEmojis { features.insert(.reactions) }
        if appConfig.meetingRoomSettings.allowSettings { features.insert(.settings) }
        if appConfig.meetingRoomSettings.allowFeedback { features.insert(.feedback) }
        #if !os(macOS)
            if appConfig.meetingRoomSettings.allowPictureInPicture {
                features.insert(.pictureInPicture)
            }
        #endif
        if appConfig.meetingRoomSettings.allowScreenShare && !ProcessInfo.processInfo.isiOSAppOnMac {
            features.insert(.screenShare)
        }
        if appConfig.videoSettings.allowBackgroundEffects { features.insert(.backgroundEffects) }
        if appConfig.audioSettings.allowAdvancedNoiseSuppression { features.insert(.audioEffects) }
        if appConfig.audioSettings.allowAudioDiagnostics { features.insert(.audioDiagnostics) }
        if isCallKitSupported {
            features.insert(.callKit)
        }
        return features
    }

    /// Mock calls must not register with native CallKit: simulator telephony can
    /// terminate them asynchronously and take unrelated UI flows to the goodbye page.
    func meetingRoomFeatures(isE2EEnabled: Bool) -> Set<MeetingRoomFeature> {
        let features = meetingRoomEnabledFeatures
        return isE2EEnabled ? features.subtracting([.callKit]) : features
    }

    // MARK: - Archiving feature (goodbye page)

    #if ARCHIVING_ENABLED
        lazy var archivingStatusDataSource = DefaultArchivingStatusDataSource()

        @MainActor
        lazy var archivingFactory = ArchivingFactory(
            archivesRepository: archivesRepository,
            archivingDataSource: archivingDataSource,
            archivingStatusDataSource: archivingStatusDataSource,
            sessionKeyProvider: sessionKeyHolder)

        lazy var archivingDataSource: ArchivingDataSource = DefaultArchivingDataSource(
            baseURL: baseURL,
            httpClient: httpClient)

        @MainActor
        lazy var archivesRepository: ArchivesRepository = {
            DefaultArchivesRepository(archivesDataSource: archivesDataSource)
        }()

        lazy var archivesDataSource: ArchivesDataSource = HTTPArchivesDataSource(
            baseURL: baseURL,
            httpClient: httpClient,
            jsonDecoder: jsonDecoder)
    #endif

    // MARK: - Background effects feature (waiting room)

    #if BACKGROUND_EFFECTS_ENABLED
        lazy var backgroundEffectsRepository: BackgroundEffectsRepository = DefaultBackgroundEffectsRepository(
            bundle: .init(for: DefaultBackgroundEffectsRepository.self),
            storageProvider: DefaultBackgroundEffectsStorageProvider(
                fileManager: .default,
                searchPathDirectory: .cachesDirectory,
                pathComponent: "video_backgrounds"
            )
        )

        lazy var userBackgroundRepository: UserBackgroundRepository = DefaultUserBackgroundRepository(
            storageProvider: DefaultBackgroundEffectsStorageProvider(
                fileManager: .default,
                searchPathDirectory: .documentDirectory,
                pathComponent: "user_backgrounds"
            )
        )

        lazy var videoEffectRepository: VideoEffectRepository = DefaultVideoEffectRepository()

        lazy var backgroundEffectFactory = BackgroundEffectFactory(
            getBackgroundsUseCase: DefaultGetBackgroundsUseCase(
                backgroundEffectsRepository: backgroundEffectsRepository,
                userBackgroundRepository: userBackgroundRepository
            ),
            addBackgroundUseCase: DefaultAddBackgroundUseCase(
                userBackgroundRepository: userBackgroundRepository
            ),
            deleteBackgroundUseCase: DefaultDeleteBackgroundUseCase(
                userBackgroundRepository: userBackgroundRepository
            ),
            remainingSlotsPublisher: userBackgroundRepository.remainingSlotsPublisher,
            videoEffectRepository: videoEffectRepository
        )
    #endif

    // MARK: - Settings feature (waiting room)

    /// Fresh-install video resolution, as `"WIDTHxHEIGHT"`. E2E override when enabled, pass-through otherwise.
    var defaultVideoResolutionString: String {
        let e2eOverride = E2EConfiguration.isEnabled ? E2EConfiguration.defaultResolutionOverride : nil
        return e2eOverride ?? appConfig.videoSettings.defaultResolution
    }

    #if SETTINGS_ENABLED
        lazy var settingsRepository: PublisherSettingsRepository = makeSettingsRepository()

        private func makeSettingsRepository() -> PublisherSettingsRepository {
            let defaultResolution = SettingsVideoResolution(appConfigString: defaultVideoResolutionString)
            let defaultPreferences = PublisherSettingsPreferences(videoResolution: defaultResolution)
            let repository = UserDefaultsSettingsRepository(defaultPreferences: defaultPreferences)
            Task { await repository.setup() }
            return repository
        }

        lazy var settingsFactory = SettingsFactory(
            repository: settingsRepository,
            statsDataSource: InMemoryStatsRepository(),
            isCaptionsTranslationAvailable: appConfig.meetingRoomSettings.allowCaptions
                && appConfig.meetingRoomSettings.allowCaptionTranslation,
            showsTranscriptionSummary: appConfig.meetingRoomSettings.allowPostCallTranscription)
    #endif

    // MARK: - AudioEffects feature (waiting room)

    #if AUDIOEFFECTS_ENABLED
        lazy var defaultNoiseSuppressionStatusDataSource = DefaultNoiseSuppressionStatusDataSource()

        lazy var audioEffectsFactory = AudioEffectsFactory(
            publisherRepository: publisherRepository,
            disableNoiseSuppressionUseCase: DefaultDisableNoiseSuppressionUseCase(
                noiseSuppressionStatusDataSource: defaultNoiseSuppressionStatusDataSource
            ),
            enableNoiseSuppressionUseCase: DefaultEnableNoiseSuppressionUseCase(
                noiseSuppressionStatusDataSource: defaultNoiseSuppressionStatusDataSource
            )
        )
    #endif
}
