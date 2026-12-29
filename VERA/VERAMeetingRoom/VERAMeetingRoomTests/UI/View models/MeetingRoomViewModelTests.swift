//
//  Created by Vonage on 29/7/25.
//

import Combine
import Foundation
import SwiftUI
import Testing
import VERACommonUI
import VERADomain
import VERATestHelpers

@testable import VERAMeetingRoom

@MainActor
@Suite("MeetingRoomViewModel tests")
struct MeetingRoomViewModelTests {

    enum Error: Swift.Error {
        case nilValue
    }

    @Test
    @MainActor
    func initialStateIsContentIsLoading() async throws {
        let sut = makeSUT()
        #expect(sut.state == .loading)
    }

    @Test
    @MainActor
    func loadUI_loadsACall() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let roomName = "heart-of-gold"
        let sut = makeSUT(
            roomName: roomName,
            connectToRoomUseCase: connectToRoomUseCase)

        #expect(sut.state == .loading)

        await sut.loadUI()

        let contentState = try await getContentState(sut)

        #expect(connectToRoomUseCase.recordedActions == [.connect(roomName)])

        #expect(sut.currentCall != nil)
        #expect(contentState.isMicEnabled == false)
        #expect(contentState.isCameraEnabled == false)
        #expect(contentState.participantsCount == 0)
    }

    @Test
    @MainActor
    func callingLoadUITwiceDoesNotConnectTwoRooms() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let roomName = "heart-of-gold"
        let sut = makeSUT(
            roomName: roomName,
            connectToRoomUseCase: connectToRoomUseCase)

        #expect(sut.state == .loading)

        await sut.loadUI()
        await sut.loadUI()

        let contentState = try await getContentState(sut)

        #expect(connectToRoomUseCase.recordedActions == [.connect(roomName)])

        #expect(sut.currentCall != nil)
        #expect(contentState.isMicEnabled == false)
        #expect(contentState.isCameraEnabled == false)
        #expect(contentState.participantsCount == 0)
    }

    @Test
    @MainActor
    func callingLoadUICanFailAndShouldShowAnError() async throws {
        let connectToRoomUseCase = makeFailingMockConnectToRoomUseCase()
        let sut = makeSUT(
            connectToRoomUseCase: connectToRoomUseCase)

        #expect(sut.state == .loading)

        await sut.loadUI()

        #expect(sut.currentCall == nil)
    }

    @Test
    @MainActor
    func loadUINavigatesBackWithoutAlertWhenConnectThrowsUnauthorized() async throws {
        try await assertLoadUINavigatesBackWithoutAlert(on: UnauthorizedError())
    }

    @Test
    @MainActor
    func loadUINavigatesBackWithoutAlertWhenConnectThrowsAuthenticationError() async throws {
        try await assertLoadUINavigatesBackWithoutAlert(on: AuthenticationError())
    }

    @MainActor
    private func assertLoadUINavigatesBackWithoutAlert(on error: Swift.Error) async throws {
        let roomName = "heart-of-gold"
        var didNavigateBack = false
        var didPresentAlert = false
        let sut = makeSUT(
            roomName: roomName,
            connectToRoomUseCase: makeThrowingConnectToRoomUseCase(error: error),
            actionHandler: { action in
                switch action {
                case .navigateToWaitingRoom(let name) where name == roomName:
                    didNavigateBack = true
                case .presentAlert:
                    didPresentAlert = true
                default:
                    break
                }
            }
        )

        await sut.loadUI()

        #expect(sut.currentCall == nil)
        // The auth catch branches navigate back and must not surface an error alert.
        #expect(didNavigateBack)
        #expect(!didPresentAlert)
    }

    @Test
    @MainActor
    func callingLoadUICanFailAndShouldNavigateBackAfterConfirmation() async throws {
        let connectToRoomUseCase = makeFailingMockConnectToRoomUseCase()
        var alertErrorTriggered = false

        await confirmation("Alert should be presented") { confirm in
            let sut = makeSUT(
                connectToRoomUseCase: connectToRoomUseCase,
                actionHandler: { action in
                    if case .presentAlert = action {
                        alertErrorTriggered = true
                        confirm()
                    }
                }
            )

            #expect(sut.state == .loading)

            await sut.loadUI()
        }

        #expect(alertErrorTriggered, "Alert should be presented")
    }

    @Test
    @MainActor
    func initialLayoutIsActiveSpeaker() async throws {
        let sut = makeSUT()

        await sut.loadUI()

        let contentState = try await getContentState(sut)

        #expect(contentState.layout == .activeSpeaker)
    }

    @Test
    @MainActor
    func layoutToggleSwitchesToGridLayout() async throws {
        let sut = makeSUT()

        await sut.loadUI()

        sut.onToggleLayout()

        await delay()

        let contentState = try await getContentState(sut)

        #expect(contentState.layout == .grid)
    }

    @Test
    @MainActor
    func meetingRoomOpensInActiveSpeakerLayoutWhenConfiguredSo() async throws {
        let configuration = MeetingRoomConfiguration(defaultLayoutMode: .activeSpeaker)
        let contentState = try await when(given: configuration)
        #expect(contentState.layout == .activeSpeaker)
    }

    @Test
    @MainActor
    func meetingRoomOpensInGridLayoutWhenConfiguredSo() async throws {
        let configuration = MeetingRoomConfiguration(defaultLayoutMode: .grid)
        let contentState = try await when(given: configuration)
        #expect(contentState.layout == .grid)
    }

    @Test
    @MainActor
    func toggleFromGridDefaultSwitchesToActiveSpeakerLayout() async throws {
        let sut = makeSUT(configuration: MeetingRoomConfiguration(defaultLayoutMode: .grid))

        await sut.loadUI()

        sut.onToggleLayout()

        await delay()

        let contentState = try await getContentState(sut)

        #expect(contentState.layout == .activeSpeaker)
    }

    @Test
    @MainActor
    func toggleMicNotifiesToCurrentCall() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let call = connectToRoomUseCase.call
        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        sut.currentCall = call

        #expect(call.recordedActions == [])

        sut.onToggleMic()

        #expect(call.recordedActions == [.toggleLocalAudio])
    }

    @Test
    @MainActor
    func toggleCameraNotifiesToCurrentCall() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let call = connectToRoomUseCase.call
        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        sut.currentCall = call

        #expect(call.recordedActions == [])

        sut.onToggleCamera()

        #expect(call.recordedActions == [.toggleLocalVideo])
    }

    @Test
    @MainActor
    func cameraSwitchNotifiesToCurrentCall() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let call = connectToRoomUseCase.call
        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        sut.currentCall = call

        #expect(call.recordedActions == [])

        sut.onCameraSwitch()

        #expect(call.recordedActions == [.toggleLocalCamera])
    }

    @Test
    @MainActor
    func forceMuteActionRequestsConfirmationForEligibleRemoteParticipant() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let call = MockCall()
        connectToRoomUseCase.call = call
        var presentedAlert: AlertItem?
        let sut = makeSUT(
            connectToRoomUseCase: connectToRoomUseCase,
            actionHandler: { action in
                if case .presentAlert(let alert) = action {
                    presentedAlert = alert
                }
            })

        await sut.loadUI()
        call._participantsPublisher.send(
            ParticipantsState(
                localParticipant: nil,
                participants: [makeMockParticipant(id: "p1", name: "Arthur")],
                activeParticipantId: nil
            )
        )

        let state = try? await waitForContentState(sut) { $0.participants.first?.canForceMute == true }
        let participant = try #require(state?.participants.first)

        participant.onForceMute?()
        await delay()

        #expect(call.forceMutedParticipantIDs.isEmpty)
        let alert = try #require(presentedAlert)
        #expect(alert.title == "Mute Arthur for everyone in the call? Only Arthur can unmute themselves.")
        #expect(alert.message == "")
        #expect(alert.okAction == "Mute")
        #expect(alert.cancelAction == "Cancel")
        #expect(alert.onConfirm != nil)
        #expect(sut.toast == nil)
    }

    @Test
    @MainActor
    func forceMuteConfirmationUsesLocalizedText() {
        let sut = ForceMuteConfirmation(participantId: "p1", participantName: "Arthur")

        #expect(sut.id == "p1")
        #expect(sut.message == "Mute Arthur for everyone in the call? Only Arthur can unmute themselves.")
        #expect(ForceMuteConfirmation.cancelButtonTitle == "Cancel")
        #expect(ForceMuteConfirmation.muteButtonTitle == "Mute")
    }

    @Test
    @MainActor
    func confirmingForceMuteExecutesActionAndShowsSuccessToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let call = MockCall()
        connectToRoomUseCase.call = call
        var presentedAlert: AlertItem?
        let sut = makeSUT(
            connectToRoomUseCase: connectToRoomUseCase,
            actionHandler: { action in
                if case .presentAlert(let alert) = action {
                    presentedAlert = alert
                }
            })

        await sut.loadUI()
        sut.onForceMute(participantId: "p1", participantName: "Arthur")
        await delay()

        try #require(presentedAlert).onConfirm?()
        await delay()

        #expect(call.forceMutedParticipantIDs == ["p1"])
        #expect(sut.toast == .init(message: "Arthur was muted.", mode: .success))
    }

    @Test
    @MainActor
    func dismissingForceMuteConfirmationDoesNotExecuteAction() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let call = MockCall()
        connectToRoomUseCase.call = call
        var presentedAlert: AlertItem?
        let sut = makeSUT(
            connectToRoomUseCase: connectToRoomUseCase,
            actionHandler: { action in
                if case .presentAlert(let alert) = action {
                    presentedAlert = alert
                }
            })

        await sut.loadUI()
        sut.onForceMute(participantId: "p1", participantName: "Arthur")
        await delay()

        #expect(presentedAlert != nil)
        #expect(call.forceMutedParticipantIDs.isEmpty)
        #expect(sut.toast == nil)
    }

    @Test
    @MainActor
    func forceMuteActionIsAddedWithoutCheckingCapability() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let call = MockCall()
        connectToRoomUseCase.call = call
        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)

        await sut.loadUI()
        call._participantsPublisher.send(
            ParticipantsState(
                localParticipant: nil,
                participants: [makeMockParticipant(id: "p1")],
                activeParticipantId: nil
            )
        )

        let state = try? await waitForContentState(sut) { $0.participantsCount == 1 }

        #expect(state?.participants.first?.canForceMute == true)
    }

    @Test
    @MainActor
    func forceMuteActionIsNotAddedForMutedOrScreenShareParticipants() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let call = MockCall()
        connectToRoomUseCase.call = call
        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)

        await sut.loadUI()
        call._participantsPublisher.send(
            ParticipantsState(
                localParticipant: nil,
                participants: [
                    makeMockParticipant(id: "muted", isMicEnabled: false),
                    makeMockParticipant(id: "screen", isScreenshare: true),
                ],
                activeParticipantId: nil
            )
        )

        let state = try? await waitForContentState(sut) { $0.participants.count == 2 }

        #expect(state?.participants.allSatisfy { !$0.canForceMute } == true)
    }

    @Test
    @MainActor
    func forceMuteActionIsNotAddedForLocalParticipant() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let call = MockCall()
        connectToRoomUseCase.call = call
        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)

        await sut.loadUI()
        call._participantsPublisher.send(
            ParticipantsState(
                localParticipant: makeMockParticipant(id: "local", isRemote: false),
                participants: [],
                activeParticipantId: nil
            )
        )

        let state = try? await waitForContentState(sut) { $0.participants.first?.id == "local" }

        #expect(state?.participants.first?.canForceMute == false)
    }

    @Test
    @MainActor
    func forceMuteWithoutCurrentCallDoesNothing() async {
        var didPresentAlert = false
        let sut = makeSUT(actionHandler: { action in
            if case .presentAlert = action {
                didPresentAlert = true
            }
        })

        sut.onForceMute(participantId: "p1", participantName: "Marvin")
        await delay()

        #expect(sut.toast == nil)
        #expect(!didPresentAlert)
    }

    @Test
    @MainActor
    func forceMuteFailureShowsErrorToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let call = MockCall()
        call.forceMuteError = MockForceMuteError.requestFailed
        connectToRoomUseCase.call = call
        var presentedAlert: AlertItem?
        let sut = makeSUT(
            connectToRoomUseCase: connectToRoomUseCase,
            actionHandler: { action in
                if case .presentAlert(let alert) = action {
                    presentedAlert = alert
                }
            })

        await sut.loadUI()
        call._participantsPublisher.send(
            ParticipantsState(
                localParticipant: nil,
                participants: [makeMockParticipant(id: "p1", name: "Trillian")],
                activeParticipantId: nil
            )
        )

        let state = try? await waitForContentState(sut) { $0.participants.first?.canForceMute == true }
        let participant = try #require(state?.participants.first)

        participant.onForceMute?()
        await delay()
        #expect(call.forceMutedParticipantIDs.isEmpty)

        try #require(presentedAlert).onConfirm?()
        await delay()

        #expect(sut.toast?.mode == .failure)
    }

    @Test
    @MainActor
    func endCall_invokesDisconnectUseCase() async throws {
        let sessionRepository = makeMockSessionRepository()
        let connectToRoomUseCase = DefaultConnectToRoomUseCase(
            sessionRepository: sessionRepository)
        let disconnectRoomUseCase = makeMockDisconnectRoomUseCase()

        let sut = makeSUT(
            connectToRoomUseCase: connectToRoomUseCase,
            disconnectRoomUseCase: disconnectRoomUseCase
        )
        await sut.loadUI()

        let contentState = try await getContentState(sut)

        #expect(sut.currentCall != nil)
        #expect(contentState.isMicEnabled == false)
        #expect(contentState.isCameraEnabled == false)
        #expect(contentState.participantsCount == 0)

        sut.endCall()

        await delay()

        #expect(disconnectRoomUseCase.recordedActions == [.disconnect])
    }

    @Test
    @MainActor
    func endCallShowsErrorIfDisconnectCallFails() async throws {
        let sessionRepository = makeMockSessionRepository()
        let connectToRoomUseCase = DefaultConnectToRoomUseCase(
            sessionRepository: sessionRepository)
        let disconnectRoomUseCase = makeFailingMockDisconnectRoomUseCase(
            sessionRepository: sessionRepository,
            publisherRepository: makeMockVERAPublisherRepository())

        let sut = makeSUT(
            connectToRoomUseCase: connectToRoomUseCase,
            disconnectRoomUseCase: disconnectRoomUseCase
        )
        await sut.loadUI()

        _ = try await getContentState(sut)

        #expect(sut.currentCall != nil)

        sut.endCall()

        await delay()

        #expect(sut.currentCall == nil)
    }

    @Test
    @MainActor
    func uiProviderButtonsAreLoadedOnLoadUI() async throws {
        let sut = makeSUT(
            uiProvider: DefaultMeetingRoomUIProvider(bottomBarButtons: {
                [
                    BottomBarButton(
                        id: "custom-button",
                        label: "Custom",
                        image: Image(systemName: "star"),
                        action: {}
                    )
                ]
            })
        )

        await sut.loadUI()

        #expect(sut.extraButtons.map(\.id) == ["custom-button"])
    }

    @Test
    @MainActor
    func uiProviderUpdatesRefreshExtraButtons() async throws {
        let updates = PassthroughSubject<Void, Never>()
        var bottomBarButtonsCallCount = 0
        let sut = makeSUT(
            uiProvider: DefaultMeetingRoomUIProvider(
                bottomBarButtons: {
                    bottomBarButtonsCallCount += 1
                    return []
                },
                updates: updates.eraseToAnyPublisher()
            )
        )

        #expect(bottomBarButtonsCallCount == 0)

        await sut.loadUI()

        // Initial status subscriptions also refresh buttons; settle them before measuring
        // the single refresh caused by the explicit provider update below.
        _ = try await getContentState(sut)
        let baselineCallCount = bottomBarButtonsCallCount

        updates.send(())

        await delay()

        #expect(bottomBarButtonsCallCount == baselineCallCount + 1)
    }

    @Test
    @MainActor
    func defaultUIProviderBottomBarContentIsNil() {
        let provider = DefaultMeetingRoomUIProvider()

        #expect(provider.bottomBarContent(context: makeBottomBarContext()) == nil)
    }

    @Test
    @MainActor
    func configurableUIProviderReturnsBottomBarContent() {
        let provider = DefaultMeetingRoomUIProvider(
            bottomBarButtons: { [] },
            bottomBarContent: { _ in AnyView(Text("Custom bottom bar")) }
        )

        #expect(provider.bottomBarContent(context: makeBottomBarContext()) != nil)
    }

    @Test
    @MainActor
    func externalButtonsUpdateRefreshesExtraButtons() async throws {
        let externalButtonsUpdates = PassthroughSubject<Void, Never>()
        var getExternalButtonsCallCount = 0
        let sut = makeSUT(
            externalButtonsUpdates: externalButtonsUpdates.eraseToAnyPublisher(),
            getExternalButtons: {
                getExternalButtonsCallCount += 1
                return []
            }
        )

        #expect(getExternalButtonsCallCount == 0)

        await sut.loadUI()

        _ = try await getContentState(sut)
        let baselineCallCount = getExternalButtonsCallCount

        externalButtonsUpdates.send(())

        await delay()

        #expect(getExternalButtonsCallCount == baselineCallCount + 1)
    }

    @Test
    func checkRoomURL() async throws {
        guard let url = URL(string: "https://example.com") else { throw Error.nilValue }
        let roomName = "heart-of-gold"
        let sut = makeSUT(
            roomName: roomName,
            baseURL: url)

        await sut.loadUI()

        let contentState = try await getContentState(sut)
        #expect(contentState.roomURL == url.appendingPathComponent("room").appendingPathComponent(roomName))
    }

    @Test
    func activateMicrophoneControlIfActivatedInAppConfig() async throws {
        let configuration = MeetingRoomConfiguration(allowMicrophoneControl: true)

        let contentState = try await when(given: configuration)

        #expect(contentState.allowMicrophoneControl == true)
    }

    @Test
    func deactivateMicrophoneControlIfDeactivatedInAppConfig() async throws {
        let configuration = MeetingRoomConfiguration(allowMicrophoneControl: false)

        let contentState = try await when(given: configuration)

        #expect(contentState.allowMicrophoneControl == false)
    }

    @Test
    func activateCameraControlIfActivatedInAppConfig() async throws {
        let configuration = MeetingRoomConfiguration(allowCameraControl: true)

        let contentState = try await when(given: configuration)

        #expect(contentState.allowCameraControl == true)
    }

    @Test
    func deactivateCameraControlIfDeactivatedInAppConfig() async throws {
        let configuration = MeetingRoomConfiguration(allowCameraControl: false)

        let contentState = try await when(given: configuration)

        #expect(contentState.allowCameraControl == false)
    }

    @Test
    func showParticipantListIfActivatedInAppConfig() async throws {
        let configuration = MeetingRoomConfiguration(showParticipantList: true)

        let contentState = try await when(given: configuration)

        #expect(contentState.showParticipantList == true)
    }

    @Test
    func hideParticipantListIfDeactivatedInAppConfig() async throws {
        let configuration = MeetingRoomConfiguration(showParticipantList: false)

        let contentState = try await when(given: configuration)

        #expect(contentState.showParticipantList == false)
    }

    @Test
    @MainActor
    func ifThereIsNoCameraPermissionCameraShouldNotBeEnabled() async throws {
        let checkCameraAuthorizationStatusUseCase = makeMockCheckCameraAuthorizationStatusUseCase(
            permissionStatus: .denied)
        let sut = makeSUT(
            checkCameraAuthorizationStatusUseCase: checkCameraAuthorizationStatusUseCase)

        await sut.loadUI()

        let contentState = try await getContentState(sut)

        #expect(contentState.isCameraEnabled == false)
    }

    @Test
    @MainActor
    func ifThereIsNoMicrophonePermissionMicrophoneShouldNotBeEnabled() async throws {
        let checkMicrophoneAuthorizationStatusUseCase = makeMockCheckMicrophoneAuthorizationStatusUseCase(
            permissionStatus: .denied)
        let sut = makeSUT(
            checkMicrophoneAuthorizationStatusUseCase: checkMicrophoneAuthorizationStatusUseCase)

        await sut.loadUI()

        let contentState = try await getContentState(sut)

        #expect(contentState.isMicEnabled == false)
    }

    @Test("Given toggling the microphone, When the permission was denied, Then should present the Settings Alert")
    func toogleMicShouldShowSettingsMessage() async {
        let mockCheckMicUseCase = makeMockCheckMicrophoneAuthorizationStatusUseCase(permissionStatus: .denied)

        let roomName = "test-room"
        var navigateToSettingsAlert = false

        await confirmation("Alert should presented for settings") { confirm in
            let sut = makeSUT(
                roomName: roomName, checkMicrophoneAuthorizationStatusUseCase: mockCheckMicUseCase,
                actionHandler: {
                    action in
                    switch action {
                    case .presentAlert(let item):
                        navigateToSettingsAlert = item.title == "Check Settings"
                        confirm()
                    default: break
                    }
                })
            sut.onToggleMic()
        }

        #expect(navigateToSettingsAlert, "Should present Settings Alert")
    }

    @Test(
        "Given toggling the microphone presents a settings alert, When the user confirms, Then the app navigates to App Settings"
    )
    @MainActor
    func toogleMicShouldShowSettingsMessageConfirmAndMoveToAppSetting() async {
        let mockCheckMicUseCase = makeMockCheckMicrophoneAuthorizationStatusUseCase(permissionStatus: .denied)

        let roomName = "test-room"
        var navigateToSettingsAlert = false

        await confirmation("App settings should be presented") { confirm in
            let sut = makeSUT(
                roomName: roomName, checkMicrophoneAuthorizationStatusUseCase: mockCheckMicUseCase,
                actionHandler: {
                    action in
                    switch action {
                    case .presentAlert(let item):
                        item.onConfirm?()
                    case .navigateToSettings:
                        navigateToSettingsAlert = true
                        confirm()
                    default: break
                    }
                })
            sut.onToggleMic()
        }

        #expect(navigateToSettingsAlert, "Should present App Settings")
    }

    @Test("Given toggling the camera, When the camera permission was denied, Then should present the Settings Alert")
    func toogleCameraShouldShowSettingsMessage() async {
        let mockCheckCameraUseCase = makeMockCheckCameraAuthorizationStatusUseCase(permissionStatus: .denied)
        let roomName = "test-room"
        var navigateToSettingsAlert = false

        await confirmation("Alert Setting should presented") { confirm in
            let sut = makeSUT(
                roomName: roomName, checkCameraAuthorizationStatusUseCase: mockCheckCameraUseCase,
                actionHandler: {
                    action in
                    switch action {
                    case .presentAlert(let item):
                        navigateToSettingsAlert = item.title == "Check Settings"
                        confirm()
                    default: break
                    }
                })
            sut.onToggleCamera()
        }

        #expect(navigateToSettingsAlert, "Should present Settings Alert")
    }

    @Test(
        "Given toggling the camera presents the Alert Settings, When the user confirms, Then the app navigates to App Settings"
    )
    @MainActor
    func toogleCameraShouldShowSettingsMessageUserConfirmsAndNavigatesToAppSetting() async {
        let mockCheckCameraUseCase = makeMockCheckCameraAuthorizationStatusUseCase(permissionStatus: .denied)

        let roomName = "test-room"
        var navigateToSettingsAlert = false

        await confirmation("App settings should be presented") { confirm in
            let sut = makeSUT(
                roomName: roomName, checkCameraAuthorizationStatusUseCase: mockCheckCameraUseCase,
                actionHandler: {
                    action in
                    switch action {
                    case .presentAlert(let item):
                        item.onConfirm?()
                    case .navigateToSettings:
                        navigateToSettingsAlert = true
                        confirm()
                    default: break
                    }
                })
            sut.onToggleCamera()
        }

        #expect(navigateToSettingsAlert, "Should present App Settings")
    }

    // MARK: - Noise Suppression Tests

    @Test("Initial noise suppression state is idle")
    @MainActor
    func initialNoiseSuppressionStateIsIdle() async throws {
        let dataSource = makeMockNoiseSuppressionStatusDataSource()
        let sut = makeSUT(noiseSuppressionStatusDataSource: dataSource)

        await sut.loadUI()

        let contentState = try await getContentState(sut)

        #expect(contentState.noiseSuppressionState == .idle)
    }

    @Test("When noise suppression is enabled, state updates to enabled")
    @MainActor
    func whenNoiseSuppressionIsEnabled_stateUpdatesToEnabled() async throws {
        let dataSource = makeMockNoiseSuppressionStatusDataSource()
        let sut = makeSUT(noiseSuppressionStatusDataSource: dataSource)

        await sut.loadUI()

        let initialState = try await getContentState(sut)
        #expect(initialState.noiseSuppressionState == .idle)

        dataSource.set(state: .enabled)

        let updatedState = try? await waitForContentState(sut) { $0.noiseSuppressionState == .enabled }

        #expect(updatedState?.noiseSuppressionState == .enabled)
    }

    @Test("When noise suppression is disabled, state updates to disabled")
    @MainActor
    func whenNoiseSuppressionIsDisabled_stateUpdatesToDisabled() async throws {
        let dataSource = makeMockNoiseSuppressionStatusDataSource()
        let sut = makeSUT(noiseSuppressionStatusDataSource: dataSource)

        await sut.loadUI()

        dataSource.set(state: .disabled)

        let updatedState = try? await waitForContentState(sut) { $0.noiseSuppressionState == .disabled }

        #expect(updatedState?.noiseSuppressionState == .disabled)
    }

    @Test("Noise suppression state transitions are reflected in view state")
    @MainActor
    func noiseSuppressionStateTransitionsAreReflectedInViewState() async throws {
        let dataSource = makeMockNoiseSuppressionStatusDataSource()
        let sut = makeSUT(noiseSuppressionStatusDataSource: dataSource)

        await sut.loadUI()

        // Idle -> Enabled
        dataSource.set(state: .enabled)

        let enabledState = try? await waitForContentState(sut) { $0.noiseSuppressionState == .enabled }

        #expect(enabledState?.noiseSuppressionState == .enabled)

        // Enabled -> Disabled
        dataSource.set(state: .disabled)

        let disabledState = try? await waitForContentState(sut) { $0.noiseSuppressionState == .disabled }

        #expect(disabledState?.noiseSuppressionState == .disabled)
    }

    @Test("Noise suppression changes do not affect other state properties")
    @MainActor
    func noiseSuppressionChangesDoNotAffectOtherProperties() async throws {
        let dataSource = makeMockNoiseSuppressionStatusDataSource()
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let roomName = "test-room"

        let sut = makeSUT(
            roomName: roomName,
            connectToRoomUseCase: connectToRoomUseCase,
            noiseSuppressionStatusDataSource: dataSource
        )

        await sut.loadUI()

        let initialState = try await getContentState(sut)

        dataSource.set(state: .enabled)

        let updatedState = try? await waitForContentState(sut) { $0.noiseSuppressionState == .enabled }

        // Verify other properties remain unchanged
        #expect(updatedState?.roomName == initialState.roomName)
        #expect(updatedState?.isMicEnabled == initialState.isMicEnabled)
        #expect(updatedState?.isCameraEnabled == initialState.isCameraEnabled)
        #expect(updatedState?.participantsCount == initialState.participantsCount)
    }

    // MARK: - Pin / Unpin Tests

    @Test("Given a participant, When the user pins them, Then the participant isPinned becomes true")
    @MainActor
    func pinParticipant_updatesIsPinnedToTrue() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call
        let pinnedDataSource = DefaultPinnedParticipantsDataSource()

        let sut = makeSUT(
            connectToRoomUseCase: connectToRoomUseCase,
            pinnedParticipantsDataSource: pinnedDataSource
        )

        await sut.loadUI()

        let participant = makeMockParticipant(id: "p1", name: "Alice")
        mockCall._participantsPublisher.send(
            ParticipantsState(localParticipant: nil, participants: [participant], activeParticipantId: nil)
        )

        let initialState = try? await waitForContentState(sut) { $0.participantsCount == 1 }
        #expect(initialState?.participants.first(where: { $0.id == "p1" })?.isPinned == false)

        sut.onTogglePin(participantId: "p1")

        let updatedState = try? await waitForContentState(sut) {
            $0.participants.contains(where: { $0.id == "p1" && $0.isPinned })
        }

        let pinnedParticipant = try #require(updatedState?.participants.first(where: { $0.id == "p1" }))
        #expect(pinnedParticipant.isPinned == true)
    }

    @Test("Given a pinned participant, When the user unpins them, Then the participant isPinned becomes false")
    @MainActor
    func unpinParticipant_updatesIsPinnedToFalse() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call
        let pinnedDataSource = DefaultPinnedParticipantsDataSource()

        let sut = makeSUT(
            connectToRoomUseCase: connectToRoomUseCase,
            pinnedParticipantsDataSource: pinnedDataSource
        )

        await sut.loadUI()

        let participant = makeMockParticipant(id: "p1", name: "Alice")
        mockCall._participantsPublisher.send(
            ParticipantsState(localParticipant: nil, participants: [participant], activeParticipantId: nil)
        )

        // Pin the participant first
        sut.onTogglePin(participantId: "p1")

        let pinnedState = try? await waitForContentState(sut) {
            $0.participants.contains(where: { $0.id == "p1" && $0.isPinned })
        }
        #expect(pinnedState?.participants.first(where: { $0.id == "p1" })?.isPinned == true)

        // Unpin the participant
        sut.onTogglePin(participantId: "p1")

        let updatedState = try? await waitForContentState(sut) {
            $0.participants.contains(where: { $0.id == "p1" && !$0.isPinned })
        }

        let unpinnedParticipant = try #require(updatedState?.participants.first(where: { $0.id == "p1" }))
        #expect(unpinnedParticipant.isPinned == false)
    }

    @Test("Given multiple participants, When one is pinned, Then only that participant isPinned is true")
    @MainActor
    func pinOneOfMultipleParticipants_onlyPinnedParticipantHasIsPinnedTrue() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call
        let pinnedDataSource = DefaultPinnedParticipantsDataSource()

        let sut = makeSUT(
            connectToRoomUseCase: connectToRoomUseCase,
            pinnedParticipantsDataSource: pinnedDataSource
        )

        await sut.loadUI()

        let participants = [
            makeMockParticipant(id: "p1", name: "Alice"),
            makeMockParticipant(id: "p2", name: "Bob"),
            makeMockParticipant(id: "p3", name: "Charlie"),
        ]
        mockCall._participantsPublisher.send(
            ParticipantsState(localParticipant: nil, participants: participants, activeParticipantId: nil)
        )

        let initialState = try? await waitForContentState(sut) { $0.participantsCount == 3 }
        #expect(initialState?.participantsCount == 3)

        sut.onTogglePin(participantId: "p2")

        let updatedState = try? await waitForContentState(sut) {
            $0.participants.contains(where: { $0.id == "p2" && $0.isPinned })
        }

        let stateParticipants = try #require(updatedState?.participants)

        let alice = try #require(stateParticipants.first(where: { $0.id == "p1" }))
        let bob = try #require(stateParticipants.first(where: { $0.id == "p2" }))
        let charlie = try #require(stateParticipants.first(where: { $0.id == "p3" }))

        #expect(alice.isPinned == false)
        #expect(bob.isPinned == true)
        #expect(charlie.isPinned == false)
    }

    @Test(
        "Given 3 participants are already pinned, When checking canBePinned for an unpinned participant, Then canBePinned is false"
    )
    @MainActor
    func pinCapacity_whenThreeParticipantsPinned_canBePinnedIsFalse() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call
        let pinnedDataSource = DefaultPinnedParticipantsDataSource()

        let sut = makeSUT(
            connectToRoomUseCase: connectToRoomUseCase,
            pinnedParticipantsDataSource: pinnedDataSource
        )

        await sut.loadUI()

        let participants = [
            makeMockParticipant(id: "p1", name: "Alice"),
            makeMockParticipant(id: "p2", name: "Bob"),
            makeMockParticipant(id: "p3", name: "Charlie"),
            makeMockParticipant(id: "p4", name: "Dave"),
        ]
        mockCall._participantsPublisher.send(
            ParticipantsState(localParticipant: nil, participants: participants, activeParticipantId: nil)
        )

        let initialState = try? await waitForContentState(sut) { $0.participantsCount == 4 }
        #expect(initialState?.participantsCount == 4)

        // Pin 3 participants
        sut.onTogglePin(participantId: "p1")
        sut.onTogglePin(participantId: "p2")
        sut.onTogglePin(participantId: "p3")

        let updatedState = try? await waitForContentState(sut) { state in
            state.participants.filter(\.isPinned).count == 3
        }

        let dave = try #require(updatedState?.participants.first(where: { $0.id == "p4" }))
        #expect(dave.isPinned == false)
        #expect(dave.canBePinned == false)

        // Pinned participants should still be able to toggle (unpin)
        let alice = try #require(updatedState?.participants.first(where: { $0.id == "p1" }))
        #expect(alice.isPinned == true)
        #expect(alice.canTogglePinState == true)
    }

    @Test(
        "Given 3 pinned participants including a screen share, When the screen share leaves, Then pin counter is restored and canBePinned becomes true"
    )
    @MainActor
    func pinCapacity_whenPinnedScreenShareLeaves_canBePinnedIsRestored() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call
        let pinnedDataSource = DefaultPinnedParticipantsDataSource()

        let sut = makeSUT(
            connectToRoomUseCase: connectToRoomUseCase,
            pinnedParticipantsDataSource: pinnedDataSource
        )

        await sut.loadUI()

        let participants = [
            makeMockParticipant(id: "p1", name: "Alice"),
            makeMockParticipant(id: "p2", name: "Bob"),
            makeMockParticipant(id: "p3", name: "Charlie"),
            makeMockParticipant(id: "screen1", name: "ScreenShare", isScreenshare: true),
        ]
        mockCall._participantsPublisher.send(
            ParticipantsState(localParticipant: nil, participants: participants, activeParticipantId: nil)
        )

        let initialState = try? await waitForContentState(sut) { $0.participants.count == 4 }
        #expect(initialState?.participants.count == 4)

        // Pin 3 participants: Alice, Bob, and the screen share
        sut.onTogglePin(participantId: "p1")
        sut.onTogglePin(participantId: "p2")
        sut.onTogglePin(participantId: "screen1")

        let pinnedState = try? await waitForContentState(sut) { state in
            state.participants.filter(\.isPinned).count == 3
        }

        // Verify Charlie cannot be pinned (3 slots used)
        let charlieBeforeRemoval = try #require(pinnedState?.participants.first(where: { $0.id == "p3" }))
        #expect(charlieBeforeRemoval.canBePinned == false)

        // Screen share session ends — remove it from participants
        let remainingParticipants = [
            makeMockParticipant(id: "p1", name: "Alice"),
            makeMockParticipant(id: "p2", name: "Bob"),
            makeMockParticipant(id: "p3", name: "Charlie"),
        ]
        mockCall._participantsPublisher.send(
            ParticipantsState(localParticipant: nil, participants: remainingParticipants, activeParticipantId: nil)
        )

        // Verify Charlie can now be pinned (stale screen share ID no longer counts)
        let restoredState = try? await waitForContentState(sut) { state in
            state.participants.filter(\.isPinned).count == 2
                && state.participants.first(where: { $0.id == "p3" })?.canBePinned == true
        }

        let charlieAfterRemoval = try #require(restoredState?.participants.first(where: { $0.id == "p3" }))
        #expect(charlieAfterRemoval.canBePinned == true)
        #expect(charlieAfterRemoval.isPinned == false)

        // Alice and Bob should still be pinned
        let aliceAfter = try #require(restoredState?.participants.first(where: { $0.id == "p1" }))
        let bobAfter = try #require(restoredState?.participants.first(where: { $0.id == "p2" }))
        #expect(aliceAfter.isPinned == true)
        #expect(bobAfter.isPinned == true)
    }

    // MARK: - Speaking While Muted Tests

    @Test("Given mic is enabled and audio level is high, Then no warning toast is shown")
    @MainActor
    func noToastWhenMicIsOnAndAudioLevelIsHigh() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        // Mic is enabled (default is false in SessionState.initial) — enable it
        mockCall._statePublisher.send(SessionState(isPublishingAudio: true, isPublishingVideo: false))

        // Send loud audio samples
        for _ in 0..<SpeakingWhileMutedDetector.triggerThreshold {
            mockCall._publisherAudioLevel.send(0.8)
        }

        // Wait for observable UI delivery rather than assuming one yield drains the queue.
        _ = try await waitForContentState(sut) { $0.isMicEnabled }

        #expect(sut.toast == nil)
    }

    @Test("Given mic is off and sustained loud audio, Then a warning toast appears")
    @MainActor
    func warningToastAppearsWhenMutedAndSustainedLoudAudio() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        // Mic is muted (SessionState.initial has isPublishingAudio == false by default)
        // Send triggerThreshold loud audio samples to trigger detection
        for _ in 0..<SpeakingWhileMutedDetector.triggerThreshold {
            mockCall._publisherAudioLevel.send(0.8)
        }

        let toast = await waitForToast(sut) { $0 != nil }

        #expect(toast?.message != nil)
        #expect(toast?.mode == .warning)
    }

    @Test("Audio samples from a background callback safely show the muted warning")
    func backgroundAudioSamplesShowMutedWarning() async throws {
        let connect = makeMockConnectToRoomUseCase()
        let sut = makeSUT(connectToRoomUseCase: connect)
        await sut.loadUI()
        let audio = connect.call._publisherAudioLevel
        let sampleCount = SpeakingWhileMutedDetector.triggerThreshold

        await Task.detached {
            for _ in 0..<sampleCount {
                audio.send(0.8)
            }
        }.value

        let toast = await waitForToast(sut) { $0?.mode == .warning }
        #expect(toast?.mode == .warning)
    }

    // MARK: - Archiving State Change Tests

    @Test("Given archiving starts, Then an info toast with 'recording started' is shown")
    @MainActor
    func archivingStartedShowsInfoToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        mockCall._archivingState.send(.archiving("archive-123"))

        let toast = await waitForToast(sut) { $0 != nil }

        #expect(toast?.message != nil)
        #expect(toast?.mode == .info)
    }

    @Test("Given archiving stops, Then an info toast with 'recording stopped' is shown")
    @MainActor
    func archivingStoppedShowsInfoToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        // First start archiving, then stop it
        mockCall._archivingState.send(.archiving("archive-123"))

        // Wait for the first toast to appear
        _ = await waitForToast(sut) { $0 != nil }

        // Reset toast to detect the next one
        sut.toast = nil

        mockCall._archivingState.send(.idle)

        let toast = await waitForToast(sut) { $0 != nil }

        #expect(toast?.message != nil)
        #expect(toast?.mode == .info)
    }

    @Test("Given archiving starts, Then isArchiving becomes true")
    @MainActor
    func archivingStartedUpdatesViewState() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        let initialState = try await getContentState(sut)
        #expect(initialState.archivingState == .idle)

        mockCall._archivingState.send(.archiving("archive-456"))

        let updatedState = try? await waitForContentState(sut) { $0.archivingState != .idle }

        #expect(updatedState?.archivingState == .archiving("archive-456"))
    }

    @Test("Given archiving stops after being active, Then archivingState returns to idle")
    @MainActor
    func archivingStoppedUpdatesViewState() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        mockCall._archivingState.send(.archiving("archive-456"))

        _ = (try? await waitForContentState(sut) { $0.archivingState != .idle })

        mockCall._archivingState.send(.idle)

        let updatedState = (try? await waitForContentState(sut) { $0.archivingState == .idle })

        #expect(updatedState?.archivingState == .idle)
    }

    // MARK: - Transcription State Change Tests

    @Test("Given transcription starts, Then an info toast with 'transcription started' is shown")
    @MainActor
    func transcriptionStartedShowsInfoToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        mockCall._transcriptionState.send(.archiving("transcription-123"))

        let toast = await waitForToast(sut) { $0 != nil }

        #expect(toast?.message == "Session transcription started")
        #expect(toast?.mode == .info)
    }

    @Test("Given transcription stops, Then an info toast with 'transcription stopped' is shown")
    @MainActor
    func transcriptionStoppedShowsInfoToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        mockCall._transcriptionState.send(.archiving("transcription-123"))
        _ = await waitForToast(sut) { $0 != nil }
        sut.toast = nil

        mockCall._transcriptionState.send(.idle)

        let toast = await waitForToast(sut) { $0 != nil }

        #expect(toast?.message == "Session transcription stopped")
        #expect(toast?.mode == .info)
    }

    @Test("Given transcription is already stopped, When idle is emitted again, Then no toast is shown")
    @MainActor
    func repeatedTranscriptionIdleShowsNoToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        mockCall._transcriptionState.send(.archiving("transcription-123"))
        _ = await waitForToast(sut) { $0 != nil }
        mockCall._transcriptionState.send(.idle)
        _ = await waitForToast(sut) { $0?.message == "Session transcription stopped" }
        sut.toast = nil

        mockCall._transcriptionState.send(.idle)

        let toast = await waitForToast(sut, timeout: .milliseconds(300)) { $0 != nil }
        #expect(toast == nil)
    }

    @Test("Given transcription is running, When the same state is emitted again, Then no toast is shown")
    @MainActor
    func repeatedTranscriptionStartShowsNoToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        mockCall._transcriptionState.send(.archiving("transcription-123"))
        _ = await waitForToast(sut) { $0 != nil }
        sut.toast = nil

        mockCall._transcriptionState.send(.archiving("transcription-123"))

        let toast = await waitForToast(sut, timeout: .milliseconds(300)) { $0 != nil }
        #expect(toast == nil)
    }

    @Test("Given recording is already stopped, When idle is emitted again, Then no toast is shown")
    @MainActor
    func repeatedRecordingIdleShowsNoToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        mockCall._archivingState.send(.archiving("archive-123"))
        _ = await waitForToast(sut) { $0 != nil }
        mockCall._archivingState.send(.idle)
        _ = await waitForToast(sut) { $0?.message == "Session recording stopped" }
        sut.toast = nil

        mockCall._archivingState.send(.idle)

        let toast = await waitForToast(sut, timeout: .milliseconds(300)) { $0 != nil }
        #expect(toast == nil)
    }

    @Test("Given transcription starts while recording, Then both archives are active in the view state")
    @MainActor
    func transcriptionAndRecordingAreTrackedIndependently() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        let initialState = try await getContentState(sut)
        #expect(initialState.transcriptionState == .idle)

        mockCall._archivingState.send(.archiving("recording-1"))
        mockCall._transcriptionState.send(.archiving("transcription-1"))

        let bothActive = try? await waitForContentState(sut) {
            $0.archivingState.isArchiving && $0.transcriptionState.isArchiving
        }
        #expect(bothActive?.archivingState == .archiving("recording-1"))
        #expect(bothActive?.transcriptionState == .archiving("transcription-1"))

        mockCall._archivingState.send(.idle)

        let recordingStopped = try? await waitForContentState(sut) { !$0.archivingState.isArchiving }
        #expect(recordingStopped?.transcriptionState == .archiving("transcription-1"))
    }

    @Test(
        "Transcription reset during teardown does not show a stop notification",
        arguments: [CallState.disconnecting, .disconnected])
    @MainActor
    func transcriptionResetDuringTeardownIsSilent(callState: CallState) async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let call = connectToRoomUseCase.call
        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()
        call._transcriptionState.send(.archiving("transcription-123"))
        _ = await waitForToast(sut) { $0?.message == "Session transcription started" }
        sut.toast = nil

        call._callState.send(callState)
        call._transcriptionState.send(.idle)
        await delay()

        #expect(sut.toast == nil)
    }

    @Test("A transcription reset preserves the unexpected-disconnection error")
    @MainActor
    func transcriptionResetPreservesDisconnectError() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let call = connectToRoomUseCase.call
        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()
        call._transcriptionState.send(.archiving("transcription-123"))
        _ = await waitForToast(sut) { $0?.message == "Session transcription started" }
        sut.toast = nil
        call._eventsPublisher.send(.disconnected)
        _ = await waitForToast(sut) { $0?.mode == .failure }
        let errorMessage = sut.toast?.message

        call._transcriptionState.send(.idle)
        await delay()

        #expect(sut.toast?.mode == .failure)
        #expect(sut.toast?.message == errorMessage)
    }

    @Test("Reconnection suppresses reset notifications and restores real stop notifications")
    @MainActor
    func transcriptionNotificationsResumeAfterReconnect() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let call = connectToRoomUseCase.call
        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()
        call._transcriptionState.send(.archiving("transcription-123"))
        _ = await waitForToast(sut) { $0?.message == "Session transcription started" }
        call._eventsPublisher.send(.didBeginReconnecting)
        _ = await waitForToast(sut) { $0?.mode == .warning }
        let warningMessage = sut.toast?.message

        call._transcriptionState.send(.idle)
        await delay()
        #expect(sut.toast?.mode == .warning)
        #expect(sut.toast?.message == warningMessage)

        call._eventsPublisher.send(.didReconnect)
        _ = await waitForToast(sut) { $0?.mode == .info }
        call._transcriptionState.send(.archiving("transcription-456"))
        _ = await waitForToast(sut) { $0?.message == "Session transcription started" }
        sut.toast = nil
        call._transcriptionState.send(.idle)
        let toast = await waitForToast(sut) { $0?.message == "Session transcription stopped" }
        #expect(toast?.mode == .info)
    }

    @Test("A real stop is announced when joining an already-transcribing call")
    @MainActor
    func transcriptionStopAfterActiveInitialSnapshotShowsToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let call = connectToRoomUseCase.call
        call._transcriptionState.send(.archiving("already-running"))
        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        call._transcriptionState.send(.idle)

        let toast = await waitForToast(sut) { $0?.message == "Session transcription stopped" }
        #expect(toast?.mode == .info)
    }

    // MARK: - Session Event Tests

    @Test("Given session begins reconnecting, Then a warning toast is shown")
    @MainActor
    func didBeginReconnectingShowsWarningToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        mockCall._eventsPublisher.send(.didBeginReconnecting)

        let toast = await waitForToast(sut) { $0 != nil }

        #expect(toast?.message != nil)
        #expect(toast?.mode == .warning)
    }

    @Test("Given session reconnects, Then an info toast is shown")
    @MainActor
    func didReconnectShowsInfoToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        mockCall._eventsPublisher.send(.didReconnect)

        let toast = await waitForToast(sut) { $0 != nil }

        #expect(toast?.message != nil)
        #expect(toast?.mode == .info)
    }

    @Test("Given a session error occurs, Then a failure toast with the error description is shown")
    @MainActor
    func sessionErrorShowsFailureToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        let testError = NSError(
            domain: "TestDomain", code: 42, userInfo: [NSLocalizedDescriptionKey: "Something broke"])
        mockCall._eventsPublisher.send(.error(testError))

        let toast = await waitForToast(sut) { $0 != nil }

        #expect(toast?.message == "Something broke")
        #expect(toast?.mode == .failure)
    }

    @Test("Given a session failure occurs, Then a failure toast with the error description is shown")
    @MainActor
    func sessionFailureShowsFailureToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        let testError = NSError(
            domain: "TestDomain", code: 99, userInfo: [NSLocalizedDescriptionKey: "Session lost"])
        mockCall._eventsPublisher.send(.sessionFailure(testError))

        let toast = await waitForToast(sut) { $0 != nil }

        #expect(toast?.message == "Session lost")
        #expect(toast?.mode == .failure)
    }

    @Test("Given session disconnects unexpectedly, Then a failure toast is shown")
    @MainActor
    func disconnectedShowsFailureToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        mockCall._eventsPublisher.send(.disconnected)

        let toast = await waitForToast(sut) { $0 != nil }

        #expect(toast?.message != nil)
        #expect(toast?.mode == .failure)
    }

    @Test("Given session disconnects unexpectedly, Then disconnect use case is called after timeout")
    @MainActor
    func disconnectedSchedulesDisconnection() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call
        let disconnectRoomUseCase = makeMockDisconnectRoomUseCase()

        let sut = makeSUT(
            connectToRoomUseCase: connectToRoomUseCase,
            disconnectRoomUseCase: disconnectRoomUseCase
        )
        await sut.loadUI()

        mockCall._eventsPublisher.send(.disconnected)

        // Wait for toast to appear (confirms event was handled)
        _ = await waitForToast(sut) { $0 != nil }

        // The disconnection is scheduled with a 6-second timeout.
        // We verify it was scheduled by waiting slightly longer.
        try await Task.sleep(for: .seconds(7))

        #expect(disconnectRoomUseCase.recordedActions == [.disconnect])
    }

    @Test(
        "A late disconnected event cannot schedule fallback after teardown begins",
        arguments: [CallState.disconnecting, .disconnected])
    func terminalStatePreventsLateFallback(_ state: CallState) async throws {
        let connect = makeMockConnectToRoomUseCase()
        let disconnect = makeMockDisconnectRoomUseCase()
        let sut = makeSUT(connectToRoomUseCase: connect, disconnectRoomUseCase: disconnect)
        sut.disconnectionTimeout = .milliseconds(100)
        await sut.loadUI()
        connect.call._callState.send(state)
        _ = try await waitForContentState(sut) { $0.callState == state }
        connect.call._eventsPublisher.send(.disconnected)
        _ = await waitForToast(sut) { $0?.mode == .failure }

        try await Task.sleep(for: .milliseconds(250))
        #expect(disconnect.recordedActions.isEmpty)
    }

    @Test(
        "Beginning teardown cancels a pending fallback disconnection",
        arguments: [CallState.disconnecting, .disconnected])
    func terminalStateCancelsPendingFallback(_ state: CallState) async throws {
        let connect = makeMockConnectToRoomUseCase()
        let disconnect = makeMockDisconnectRoomUseCase()
        let sut = makeSUT(connectToRoomUseCase: connect, disconnectRoomUseCase: disconnect)
        let delay = ControlledDisconnectionDelay()
        sut.disconnectionDelay = delay.sleep
        defer { delay.advance() }
        await sut.loadUI()
        connect.call._eventsPublisher.send(.disconnected)
        _ = await waitForToast(sut) { $0?.mode == .failure }
        let fallback = try #require(sut.disconnectionTask)
        let started = await pollUI(read: { delay.isWaiting }, until: { $0 })
        try #require(started)

        connect.call._callState.send(state)
        _ = try await waitForContentState(sut) { $0.callState == state }
        #expect(fallback.isCancelled)

        // Release the suspended timer only after teardown has been delivered. Joining the
        // actual fallback proves it cannot disconnect, regardless of CI scheduling speed.
        delay.advance()
        await fallback.value
        #expect(disconnect.recordedActions.isEmpty)
    }

    @Test("Duplicate disconnect events leave only one fallback task")
    func duplicateEventsDoNotLeaveMultipleFallbacks() async throws {
        let connect = makeMockConnectToRoomUseCase()
        let disconnect = makeMockDisconnectRoomUseCase()
        let sut = makeSUT(connectToRoomUseCase: connect, disconnectRoomUseCase: disconnect)
        sut.disconnectionTimeout = .milliseconds(100)
        await sut.loadUI()
        connect.call._eventsPublisher.send(.disconnected)
        _ = await waitForToast(sut) { $0?.mode == .failure }
        connect.call._eventsPublisher.send(.disconnected)

        _ = await pollUI(
            read: { disconnect.recordedActions.count },
            until: { $0 > 0 })
        try await Task.sleep(for: .milliseconds(250))
        #expect(disconnect.recordedActions == [.disconnect])
    }

    @Test("Given an idle event, Then no toast is shown")
    @MainActor
    func idleEventDoesNotShowToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        mockCall._eventsPublisher.send(.idle)

        await delay()

        #expect(sut.toast == nil)
    }

    @Test("Given a connected event, Then no toast is shown")
    @MainActor
    func connectedEventDoesNotShowToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        // Reset toast (loadUI may have triggered connected already)
        sut.toast = nil

        mockCall._eventsPublisher.send(.connected)

        await delay()

        #expect(sut.toast == nil)
    }

    @Test("Given a muteForced event, Then a warning toast is shown")
    @MainActor
    func muteForcedEventShowsWarningToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        mockCall._eventsPublisher.send(.muteForced)

        let toast = await waitForToast(sut) { $0?.message == "You were muted by the host." }

        #expect(toast == ToastItem(message: "You were muted by the host.", mode: .warning))
    }

    @Test("Given a streamReceived event, Then no toast is shown")
    @MainActor
    func streamReceivedEventDoesNotShowToast() async throws {
        let connectToRoomUseCase = makeMockConnectToRoomUseCase()
        let mockCall = connectToRoomUseCase.call

        let sut = makeSUT(connectToRoomUseCase: connectToRoomUseCase)
        await sut.loadUI()

        mockCall._eventsPublisher.send(.streamReceived(streamId: "stream-1"))

        await delay()

        #expect(sut.toast == nil)
    }

    // MARK: SUT

    func makeSUT(
        roomName: String = "a_room_name",
        baseURL: URL = .init(string: "https://example.com")!,
        connectToRoomUseCase: ConnectToRoomUseCase? = nil,
        disconnectRoomUseCase: DisconnectRoomUseCase? = nil,
        checkMicrophoneAuthorizationStatusUseCase: CheckMicrophoneAuthorizationStatusUseCase =
            makeMockCheckMicrophoneAuthorizationStatusUseCase(),
        checkCameraAuthorizationStatusUseCase: CheckCameraAuthorizationStatusUseCase =
            makeMockCheckCameraAuthorizationStatusUseCase(),
        currentCallParticipantsRepository: CurrentCallParticipantsRepository? = nil,
        configuration: MeetingRoomConfiguration = MeetingRoomConfiguration(),
        noiseSuppressionStatusDataSource: NoiseSuppressionStatusDataSource = makeMockNoiseSuppressionStatusDataSource(),
        pinnedParticipantsDataSource: PinnedParticipantsDataSource = DefaultPinnedParticipantsDataSource(),
        externalButtonsUpdates: AnyPublisher<Void, Never> = Empty().eraseToAnyPublisher(),
        getExternalButtons: @escaping @MainActor () -> [BottomBarButton] = { [] },
        uiProvider: (any MeetingRoomUIProvider)? = nil,
        actionHandler: ActionHandler? = nil
    ) -> MeetingRoomViewModel {
        MeetingRoomViewModel(
            roomName: roomName,
            baseURL: baseURL,
            connectToRoomUseCase: connectToRoomUseCase ?? makeMockConnectToRoomUseCase(),
            disconnectRoomUseCase: disconnectRoomUseCase ?? makeMockDisconnectRoomUseCase(),
            checkMicrophoneAuthorizationStatusUseCase: checkMicrophoneAuthorizationStatusUseCase,
            checkCameraAuthorizationStatusUseCase: checkCameraAuthorizationStatusUseCase,
            currentCallParticipantsRepository: currentCallParticipantsRepository
                ?? makeMockCurrentCallParticipantsRepository(),
            captionsStatusDataSource: NullCaptionsStatusDataSource(),
            configuration: configuration,
            meetingRoomNavigation: MockMeetingRoomNavigation(actionHandler, roomName: roomName),
            uiProvider: uiProvider
                ?? DefaultMeetingRoomUIProvider(
                    bottomBarButtons: getExternalButtons,
                    updates: externalButtonsUpdates
                ),
            noiseSuppressionStatusDataSource: noiseSuppressionStatusDataSource,
            pinnedParticipantsDataSource: pinnedParticipantsDataSource
        )
    }

    // MARK: Helper

    // UI state can contain render closures and views. Keep both reads and predicates
    // on the UI actor instead of transferring those values through the generic poller.
    @MainActor
    private func pollUI<Value>(
        timeout: Duration = .seconds(2),
        read: @MainActor () -> Value,
        until predicate: @MainActor (Value) -> Bool
    ) async -> Value {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        var value = read()
        while !predicate(value) && !Task.isCancelled {
            guard ContinuousClock.now < deadline else { return value }
            do {
                try await Task.sleep(for: .milliseconds(10))
            } catch {
                return value
            }
            value = read()
        }
        return value
    }


    /// Polls `state` on the main actor until a `.content` state satisfying `predicate`
    /// appears, or the timeout elapses. Throws if no matching content state is reached.
    func waitForContentState(
        _ sut: MeetingRoomViewModel,
        timeout: Duration = .seconds(2),
        predicate: @escaping @MainActor (MeetingRoomState) -> Bool = { _ in true }
    ) async throws -> MeetingRoomState {
        let content = await pollUI(
            timeout: timeout,
            read: { sut.state.contentState },
            until: { content in
                guard let content else { return false }
                return predicate(content)
            }
        )
        guard let content, predicate(content) else { throw Error.nilValue }
        return content
    }

    func getContentState(_ sut: MeetingRoomViewModel) async throws -> MeetingRoomState {
        try await waitForContentState(sut)
    }

    /// Polls `toast` on the main actor until `predicate` holds or the timeout elapses.
    @discardableResult
    func waitForToast(
        _ sut: MeetingRoomViewModel,
        timeout: Duration = .seconds(2),
        predicate: @escaping @MainActor (ToastItem?) -> Bool
    ) async -> ToastItem? {
        await pollUI(
            timeout: timeout,
            read: { sut.toast },
            until: predicate
        )
    }

    func when(given configuration: MeetingRoomConfiguration) async throws -> MeetingRoomState {
        let sut = makeSUT(configuration: configuration)

        await sut.loadUI()

        return try await waitForContentState(sut)
    }

    @MainActor
    func makeBottomBarContext(
        state: MeetingRoomState = .initial,
        actions: MeetingRoomActions = .init(),
        buttons: [BottomBarButton] = []
    ) -> MeetingRoomBottomBarContext {
        MeetingRoomBottomBarContext(
            state: state,
            actions: actions,
            buttons: buttons,
            controls: makeBottomBarControls()
        )
    }

    @MainActor
    func makeBottomBarControls() -> MeetingRoomBottomBarControls {
        MeetingRoomBottomBarControls(
            microphone: makeControl(id: "microphone", image: "mic"),
            camera: makeControl(id: "camera", image: "video"),
            participants: makeControl(id: "participants", image: "person.2"),
            layout: makeControl(id: "layout", image: "rectangle.grid.2x2"),
            endCall: makeControl(id: "end-call", image: "phone.down.fill")
        )
    }

    @MainActor
    func makeControl(id: String, image: String) -> MeetingRoomBottomBarControl {
        MeetingRoomBottomBarControl(
            id: id,
            label: id,
            image: Image(systemName: image),
            action: {}
        )
    }
}

extension MeetingRoomViewState {
    fileprivate var contentState: MeetingRoomState? {
        if case .content(let state) = self { return state }
        return nil
    }
}

private enum MockForceMuteError: Swift.Error {
    case requestFailed
}

/// A manually released timer keeps cancellation tests independent of elapsed wall time.
@MainActor
private final class ControlledDisconnectionDelay {
    private var continuation: CheckedContinuation<Void, Never>?
    private var advanced = false
    var isWaiting: Bool { continuation != nil }

    func sleep(_ duration: Duration) async throws {
        if !advanced {
            await withCheckedContinuation { continuation = $0 }
        }
        try Task.checkCancellation()
    }

    func advance() {
        advanced = true
        let pending = continuation
        continuation = nil
        pending?.resume()
    }
}
