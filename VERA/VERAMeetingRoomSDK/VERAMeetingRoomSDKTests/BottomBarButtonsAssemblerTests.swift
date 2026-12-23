//
//  Created by Vonage on 16/4/26.
//

import Combine
import Foundation
import Testing
import VERABackgroundEffects
import VERAChat
import VERADomain
import VERAMeetingRoom
import VERAScreenShare
import VERATestHelpers

@testable import VERAMeetingRoomSDK

@Suite("BottomBarButtonsAssembler tests")
struct BottomBarButtonsAssemblerTests {

    private static let testBaseURL = URL(string: "https://api.example.com")!

    @Test("Returns empty buttons when no features are enabled")
    @MainActor
    func emptyFeaturesProducesNoButtons() {
        let container = makeContainer(enabledFeatures: [])
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: []
        )

        let buttons = assembler.buildButtons()
        #expect(buttons.isEmpty)
    }

    @Test("Chat feature produces one button")
    @MainActor
    func chatFeatureProducesOneButton() {
        let features: Set<MeetingRoomFeature> = [.chat]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        let buttons = assembler.buildButtons()
        #expect(buttons.count == 1)
        #expect(buttons.first?.id == "chat-button")
        #expect(buttons.first?.label == "Chat")
        #expect(buttons.first?.isActive == false)
        #expect(buttons.first?.overflowSelectionBehavior == .dismissBeforeAction)
    }

    @Test("Chat button is active when chat sheet is presented")
    @MainActor
    func chatButtonIsActiveWhenChatSheetIsPresented() {
        let features: Set<MeetingRoomFeature> = [.chat]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        assembler.setChatPresented(true)
        let button = assembler.buildButtons().first

        #expect(button?.id == "chat-button")
        #expect(button?.isActive == true)
    }

    @Test("Chat button includes unread badge accessory and clears it on action")
    @MainActor
    func chatButtonIncludesUnreadBadgeAccessoryAndClearsItOnAction() async {
        let features: Set<MeetingRoomFeature> = [.chat]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        let viewModel = container.chatBadgeButtonViewModel
        var didShowChat = false
        assembler.onShowChat = {
            didShowChat = true
        }

        #expect(assembler.buildButtons().first?.accessory == nil)

        container.chatMessagesRepository.addMessage(makeChatMessage("Hello"))
        await waitUntil { viewModel.unreadMessagesCount == 1 }

        let button = assembler.buildButtons().first

        #expect(button?.id == "chat-button")
        #expect(button?.accessory?.placement == .topTrailing)
        #expect(button?.accessory?.allowsHitTesting == false)
        _ = button?.accessory?.content()

        button?.action()

        #expect(didShowChat)
        #expect(viewModel.unreadMessagesCount == 0)
        #expect(assembler.buildButtons().first?.accessory == nil)
    }

    @Test("buttonsDidChange emits when chat unread count changes")
    @MainActor
    func buttonsDidChangeEmitsWhenChatUnreadCountChanges() async {
        let features: Set<MeetingRoomFeature> = [.chat]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        var didEmitUpdate = false
        let cancellable = assembler.buttonsDidChange.sink {
            didEmitUpdate = true
        }

        container.chatMessagesRepository.addMessage(makeChatMessage("Hello"))
        await waitUntil { container.chatBadgeButtonViewModel.unreadMessagesCount == 1 }
        // Allow the Observation onChange -> Task re-arm to forward the update.
        await waitUntil { didEmitUpdate }

        #expect(didEmitUpdate)
        cancellable.cancel()
    }

    @Test("Settings feature produces one button")
    @MainActor
    func settingsFeatureProducesOneButton() {
        let features: Set<MeetingRoomFeature> = [.settings]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        let buttons = assembler.buildButtons()
        #expect(buttons.count == 1)
        #expect(buttons.first?.id == "settings-button")
        #expect(buttons.first?.label == String(localized: "Settings"))
        #expect(buttons.first?.overflowSelectionBehavior == .dismissBeforeAction)
    }

    @Test("Settings button is active when settings sheet is presented")
    @MainActor
    func settingsButtonIsActiveWhenSettingsSheetIsPresented() {
        let features: Set<MeetingRoomFeature> = [.settings]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        assembler.setSettingsPresented(true)
        let button = assembler.buildButtons().first

        #expect(button?.id == "settings-button")
        #expect(button?.isActive == true)
    }

    @Test("Feedback feature produces one button from presenter")
    @MainActor
    func feedbackFeatureProducesOneButton() {
        let features: Set<MeetingRoomFeature> = [.feedback]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        let buttons = assembler.buildButtons()
        #expect(buttons.count == 1)
        #expect(buttons.first?.id == "feedback-button")
        #expect(buttons.first?.label == String(localized: "Feedback"))
        #expect(buttons.first?.isActive == false)
        #expect(buttons.first?.overflowSelectionBehavior == .dismissBeforeAction)
    }

    @Test("Feedback button is active when feedback sheet is presented")
    @MainActor
    func feedbackButtonIsActiveWhenFeedbackSheetIsPresented() {
        let features: Set<MeetingRoomFeature> = [.feedback]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        assembler.setFeedbackFormPresented(true)
        let button = assembler.buildButtons().first

        #expect(button?.id == "feedback-button")
        #expect(button?.isActive == true)
    }

    @Test("Screen share feature produces one button")
    @MainActor
    func screenShareFeatureProducesOneButton() {
        let features: Set<MeetingRoomFeature> = [.screenShare]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        let buttons = assembler.buildButtons()
        #expect(buttons.count == 1)
        #expect(buttons.first?.id == "screen-share-button")
        #expect(buttons.first?.label == String(localized: "Share Screen"))
        #expect(buttons.first?.accessory != nil)
        #expect(buttons.first?.overflowSelectionBehavior == .performActionBeforeDismiss)
    }

    @Test("Screen share button follows the capture state")
    @MainActor
    func screenShareButtonFollowsCaptureState() async {
        let features: Set<MeetingRoomFeature> = [.screenShare]
        let container = makeContainer(enabledFeatures: features)
        let controller = CapturingControllerStub()
        container.screenCaptureController = controller
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        #expect(assembler.buildButtons().first?.isActive == false)

        controller.subject.send(true)
        await waitUntil { assembler.buildButtons().first?.isActive == true }
        #expect(assembler.buildButtons().first?.isActive == true)

        controller.subject.send(false)
        await waitUntil { assembler.buildButtons().first?.isActive == false }
        #expect(assembler.buildButtons().first?.isActive == false)
    }

    @Test("Archiving button requires pre-created view model")
    @MainActor
    func archivingButtonRequiresViewModel() {
        let features: Set<MeetingRoomFeature> = [.archiving]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        // Without setting archiveButtonViewModel, no archiving button is produced
        let buttons = assembler.buildButtons()
        #expect(buttons.isEmpty)
    }

    @Test("Background effects button requires pre-created view model")
    @MainActor
    func backgroundEffectsButtonRequiresViewModel() {
        let features: Set<MeetingRoomFeature> = [.backgroundEffects]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        // Without setting backgroundEffectButtonViewModel, no effect button is produced
        let buttons = assembler.buildButtons()
        #expect(buttons.isEmpty)
    }

    @Test("Background effects button is active when effects sheet is presented")
    @MainActor
    func backgroundEffectsButtonIsActiveWhenEffectsSheetIsPresented() {
        let features: Set<MeetingRoomFeature> = [.backgroundEffects]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        let viewModel = container.backgroundEffectFactory.makeViewModel {
            MockVERAPublisher()
        }
        assembler.videoEffectsViewModel = viewModel

        assembler.setEffectsPresented(true)
        let button = assembler.buildButtons().first

        #expect(button?.id == "effects-button")
        #expect(button?.isActive == true)
        #expect(button?.overflowSelectionBehavior == .dismissBeforeAction)
    }

    @Test("Captions button requires pre-created view model")
    @MainActor
    func captionsButtonRequiresViewModel() {
        let features: Set<MeetingRoomFeature> = [.captions]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        // Without setting captionsButtonViewModel, no captions button is produced
        let buttons = assembler.buildButtons()
        #expect(buttons.isEmpty)
    }

    @Test("Reactions button requires pre-created view model")
    @MainActor
    func reactionsButtonRequiresViewModel() {
        let features: Set<MeetingRoomFeature> = [.reactions]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        // Without setting emojiButtonContainerViewModel, no reactions button is produced
        let buttons = assembler.buildButtons()
        #expect(buttons.isEmpty)
    }

    @Test("Reactions feature produces one button from presenter when view model exists")
    @MainActor
    func reactionsFeatureProducesOneButton() {
        let features: Set<MeetingRoomFeature> = [.reactions]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        assembler.emojiButtonContainerViewModel = container.reactionsFactory.makeEmojiButton().viewModel

        let buttons = assembler.buildButtons()

        #expect(buttons.count == 1)
        #expect(buttons.first?.id == "reactions-button")
        #expect(buttons.first?.label == String(localized: "Reactions"))
        #expect(buttons.first?.isActive == false)
        #expect(buttons.first?.overflowSelectionBehavior == .performActionBeforeDismiss)
        if let presentation = buttons.first?.overflowPresentation, case .headerContent = presentation {
            #expect(true)
        } else {
            #expect(false)
        }
    }

    @Test("Reactions button is active when picker overlay is presented")
    @MainActor
    func reactionsButtonIsActiveWhenPickerOverlayIsPresented() {
        let features: Set<MeetingRoomFeature> = [.reactions]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        assembler.emojiButtonContainerViewModel = container.reactionsFactory.makeEmojiButton().viewModel

        assembler.setReactionsPickerPresented(true)
        let button = assembler.buildButtons().first

        #expect(button?.id == "reactions-button")
        #expect(button?.isActive == true)
    }

    @Test("Reactions button remains present when exposing overflow header content")
    @MainActor
    func reactionsButtonRemainsPresentWhenExposingOverflowHeaderContent() {
        let features: Set<MeetingRoomFeature> = [.reactions]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        assembler.emojiButtonContainerViewModel = container.reactionsFactory.makeEmojiButton().viewModel

        let buttons = assembler.buildButtons()
        let button = buttons.first

        #expect(buttons.count == 1)
        #expect(button?.id == "reactions-button")
        if let presentation = button?.overflowPresentation, case .headerContent = presentation {
            #expect(true)
        } else {
            #expect(false)
        }
    }

    @Test("Multiple features produce multiple buttons")
    @MainActor
    func multipleFeaturesProduceMultipleButtons() {
        let features: Set<MeetingRoomFeature> = [.chat, .screenShare, .settings]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        let buttons = assembler.buildButtons()
        // chat + screenShare + settings = 3 buttons (no VM-dependent features)
        #expect(buttons.count == 3)
    }

    @Test("Audio effects button is lazily created")
    @MainActor
    func audioEffectsButtonIsLazilyCreated() {
        let features: Set<MeetingRoomFeature> = [.audioEffects]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        // Audio effects creates its view model lazily in buildButtons
        let buttons = assembler.buildButtons()
        #expect(buttons.count == 1)
        #expect(buttons.first?.label == String(localized: "Noise Suppression"))
        #expect(assembler.meetingNoiseSuppressionButtonViewModel != nil)
    }

    @Test("Audio effects button is active when noise suppression is enabled")
    @MainActor
    func audioEffectsButtonIsActiveWhenNoiseSuppressionIsEnabled() {
        let features: Set<MeetingRoomFeature> = [.audioEffects]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        _ = assembler.buildButtons()
        assembler.meetingNoiseSuppressionButtonViewModel?.state = .enabled
        let button = assembler.buildButtons().first

        #expect(button?.id == "noise-suppression-button")
        #expect(button?.isActive == true)
    }

    @Test("Transcription button requires pre-created view model")
    @MainActor
    func transcriptionButtonRequiresViewModel() {
        let features: Set<MeetingRoomFeature> = [.postCallTranscription]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        #expect(assembler.buildButtons().isEmpty)
    }

    @Test("Transcription button uses presenter metadata in idle and transcribing states")
    @MainActor
    func transcriptionButtonUsesPresenterMetadata() {
        let features: Set<MeetingRoomFeature> = [.postCallTranscription]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        let (_, viewModel) = container.archivingFactory.makeArchivingButton(kind: .transcription) { _ in }
        assembler.transcriptionButtonViewModel = viewModel

        let idleButton = assembler.buildButtons().first
        #expect(idleButton?.id == "transcription-button")
        #expect(idleButton?.label == String(localized: "Start Transcription"))
        #expect(idleButton?.accessibilityIdentifier == "archiving-start-transcription-button")
        #expect(idleButton?.isActive == false)
        #expect(idleButton?.overflowSelectionBehavior == .dismissBeforeAction)

        viewModel.state = .archiving("transcription-123")

        let activeButton = assembler.buildButtons().first
        #expect(activeButton?.label == String(localized: "Stop Transcription"))
        #expect(activeButton?.accessibilityIdentifier == "archiving-stop-transcription-button")
        #expect(activeButton?.isActive == true)
    }

    @Test("Transcription button is placed right after the record button")
    @MainActor
    func transcriptionButtonFollowsArchiveButton() {
        let features: Set<MeetingRoomFeature> = [.archiving, .postCallTranscription, .captions]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        assembler.archiveButtonViewModel = container.archivingFactory.makeArchivingButton { _ in }.viewModel
        assembler.transcriptionButtonViewModel =
            container.archivingFactory.makeArchivingButton(kind: .transcription) { _ in }.viewModel
        assembler.captionsButtonViewModel = container.captionsFactory.makeCaptionsButton().viewModel

        let ids = assembler.buildButtons().map(\.id)

        #expect(ids == ["archive-button", "transcription-button", "captions-button"])
    }

    @Test("Archive button uses presenter metadata in idle state")
    @MainActor
    func archiveButtonUsesPresenterMetadataInIdleState() {
        let features: Set<MeetingRoomFeature> = [.archiving]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        let (_, viewModel) = container.archivingFactory.makeArchivingButton { _ in }
        assembler.archiveButtonViewModel = viewModel

        let button = assembler.buildButtons().first

        #expect(button?.id == "archive-button")
        #expect(button?.label == String(localized: "Start Recording"))
        #expect(button?.accessibilityIdentifier == "archiving-start-recording-button")
        #expect(button?.isActive == false)
        #expect(button?.overflowSelectionBehavior == .dismissBeforeAction)
    }

    @Test("Archive button uses presenter metadata in archiving state")
    @MainActor
    func archiveButtonUsesPresenterMetadataInArchivingState() {
        let features: Set<MeetingRoomFeature> = [.archiving]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        let (_, viewModel) = container.archivingFactory.makeArchivingButton { _ in }
        viewModel.state = .archiving("archive-123")
        assembler.archiveButtonViewModel = viewModel

        let button = assembler.buildButtons().first

        #expect(button?.id == "archive-button")
        #expect(button?.label == String(localized: "Stop Recording"))
        #expect(button?.accessibilityIdentifier == "archiving-stop-recording-button")
        #expect(button?.isActive == true)
        #expect(button?.overflowSelectionBehavior == .dismissBeforeAction)
    }

    @Test("buttonsDidChange emits when archive button state changes")
    @MainActor
    func buttonsDidChangeEmitsWhenArchiveButtonStateChanges() {
        let features: Set<MeetingRoomFeature> = [.archiving]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        let (_, viewModel) = container.archivingFactory.makeArchivingButton { _ in }
        assembler.archiveButtonViewModel = viewModel
        var didEmitUpdate = false
        let cancellable = assembler.buttonsDidChange.sink {
            didEmitUpdate = true
        }

        viewModel.state = .archiving("archive-123")

        #expect(didEmitUpdate)
        cancellable.cancel()
    }

    @Test("buttonsDidChange emits when archive view model is assigned after subscription")
    @MainActor
    func buttonsDidChangeEmitsWhenArchiveViewModelIsAssignedAfterSubscription() {
        let features: Set<MeetingRoomFeature> = [.archiving]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        var didEmitUpdate = false
        let cancellable = assembler.buttonsDidChange.sink {
            didEmitUpdate = true
        }
        let (_, viewModel) = container.archivingFactory.makeArchivingButton { _ in }

        assembler.archiveButtonViewModel = viewModel
        viewModel.state = .archiving("archive-123")

        #expect(didEmitUpdate)
        cancellable.cancel()
    }

    @Test("buttonsDidChange emits when captions button state changes")
    @MainActor
    func buttonsDidChangeEmitsWhenCaptionsButtonStateChanges() {
        let features: Set<MeetingRoomFeature> = [.captions]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        let (_, viewModel) = container.captionsFactory.makeCaptionsButton()
        assembler.captionsButtonViewModel = viewModel
        var didEmitUpdate = false
        let cancellable = assembler.buttonsDidChange.sink {
            didEmitUpdate = true
        }

        viewModel.state = .enabled("captions-123")

        #expect(didEmitUpdate)
        cancellable.cancel()
    }

    @Test("buttonsDidChange emits when captions view model is assigned after subscription")
    @MainActor
    func buttonsDidChangeEmitsWhenCaptionsViewModelIsAssignedAfterSubscription() {
        let features: Set<MeetingRoomFeature> = [.captions]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        var didEmitUpdate = false
        let cancellable = assembler.buttonsDidChange.sink {
            didEmitUpdate = true
        }
        let (_, viewModel) = container.captionsFactory.makeCaptionsButton()

        assembler.captionsButtonViewModel = viewModel
        viewModel.state = .enabled("captions-123")

        #expect(didEmitUpdate)
        cancellable.cancel()
    }

    @Test("buttonsDidChange emits when effects view model is assigned after subscription")
    @MainActor
    func buttonsDidChangeEmitsWhenEffectsViewModelIsAssignedAfterSubscription() {
        let features: Set<MeetingRoomFeature> = [.backgroundEffects]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        var didEmitUpdate = false
        let viewModel = container.backgroundEffectFactory.makeViewModel {
            MockVERAPublisher()
        }
        // Normalize the persisted effect (UserDefaults-backed) to a known baseline so the
        // selection below is guaranteed to be an actual value change — @Observable only
        // notifies on a real change, unlike the previous @Published emission.
        viewModel.selectEffect(.none)
        let cancellable = assembler.buttonsDidChange.sink {
            didEmitUpdate = true
        }

        assembler.videoEffectsViewModel = viewModel
        viewModel.selectEffect(.blurHigh)

        #expect(didEmitUpdate)
        cancellable.cancel()
    }

    @Test("buttonsDidChange emits when reactions picker presentation changes")
    @MainActor
    func buttonsDidChangeEmitsWhenReactionsPickerPresentationChanges() {
        let features: Set<MeetingRoomFeature> = [.reactions]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        var didEmitUpdate = false
        let cancellable = assembler.buttonsDidChange.sink {
            didEmitUpdate = true
        }

        assembler.setReactionsPickerPresented(true)

        #expect(didEmitUpdate)
        cancellable.cancel()
    }

    @Test("buttonsDidChange emits when sheet presentation changes")
    @MainActor
    func buttonsDidChangeEmitsWhenSheetPresentationChanges() {
        let features: Set<MeetingRoomFeature> = [.chat]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        var didEmitUpdate = false
        let cancellable = assembler.buttonsDidChange.sink {
            didEmitUpdate = true
        }

        assembler.setChatPresented(true)

        #expect(didEmitUpdate)
        cancellable.cancel()
    }

    @Test("buttonsDidChange emits when audio effects state changes")
    @MainActor
    func buttonsDidChangeEmitsWhenAudioEffectsStateChanges() {
        let features: Set<MeetingRoomFeature> = [.audioEffects]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        _ = assembler.buildButtons()
        var didEmitUpdate = false
        let cancellable = assembler.buttonsDidChange.sink {
            didEmitUpdate = true
        }

        assembler.meetingNoiseSuppressionButtonViewModel?.state = .enabled

        #expect(didEmitUpdate)
        cancellable.cancel()
    }

    @Test("buttonsDidChange emits when injected audio effects view model state changes")
    @MainActor
    func buttonsDidChangeEmitsWhenInjectedAudioEffectsViewModelStateChanges() {
        let features: Set<MeetingRoomFeature> = [.audioEffects]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        let viewModel = container.audioEffectsFactory.makeMeetingNoiseSuppressionButton().viewModel
        assembler.meetingNoiseSuppressionButtonViewModel = viewModel
        var didEmitUpdate = false
        let cancellable = assembler.buttonsDidChange.sink {
            didEmitUpdate = true
        }

        viewModel.state = .enabled

        #expect(didEmitUpdate)
        cancellable.cancel()
    }

    @Test("cleanUp cancels view model update bindings")
    @MainActor
    func cleanUpCancelsViewModelUpdateBindings() {
        let features: Set<MeetingRoomFeature> = [.archiving]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )
        let (_, viewModel) = container.archivingFactory.makeArchivingButton { _ in }
        assembler.archiveButtonViewModel = viewModel
        var emittedUpdatesCount = 0
        let cancellable = assembler.buttonsDidChange.sink {
            emittedUpdatesCount += 1
        }

        viewModel.state = .archiving("archive-123")
        assembler.cleanUp()
        viewModel.state = .idle

        #expect(emittedUpdatesCount == 1)
        #expect(assembler.buildButtons().isEmpty)
        cancellable.cancel()
    }

    @Test("setChatPresented does not emit when value is unchanged")
    @MainActor
    func setChatPresentedDoesNotEmitWhenValueIsUnchanged() {
        let features: Set<MeetingRoomFeature> = [.chat]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(container: container, enabledFeatures: features)
        assembler.setChatPresented(true)
        var emitCount = 0
        let cancellable = assembler.buttonsDidChange.sink { emitCount += 1 }
        assembler.setChatPresented(true)
        #expect(emitCount == 0)
        cancellable.cancel()
    }

    @Test("setSettingsPresented does not emit when value is unchanged")
    @MainActor
    func setSettingsPresentedDoesNotEmitWhenValueIsUnchanged() {
        let features: Set<MeetingRoomFeature> = [.settings]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(container: container, enabledFeatures: features)
        assembler.setSettingsPresented(true)
        var emitCount = 0
        let cancellable = assembler.buttonsDidChange.sink { emitCount += 1 }
        assembler.setSettingsPresented(true)
        #expect(emitCount == 0)
        cancellable.cancel()
    }

    @Test("setEffectsPresented does not emit when value is unchanged")
    @MainActor
    func setEffectsPresentedDoesNotEmitWhenValueIsUnchanged() {
        let features: Set<MeetingRoomFeature> = [.backgroundEffects]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(container: container, enabledFeatures: features)
        assembler.setEffectsPresented(true)
        var emitCount = 0
        let cancellable = assembler.buttonsDidChange.sink { emitCount += 1 }
        assembler.setEffectsPresented(true)
        #expect(emitCount == 0)
        cancellable.cancel()
    }

    @Test("setFeedbackFormPresented does not emit when value is unchanged")
    @MainActor
    func setFeedbackFormPresentedDoesNotEmitWhenValueIsUnchanged() {
        let features: Set<MeetingRoomFeature> = [.feedback]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(container: container, enabledFeatures: features)
        assembler.setFeedbackFormPresented(true)
        var emitCount = 0
        let cancellable = assembler.buttonsDidChange.sink { emitCount += 1 }
        assembler.setFeedbackFormPresented(true)
        #expect(emitCount == 0)
        cancellable.cancel()
    }

    @Test("setReactionsPickerPresented does not emit when value is unchanged")
    @MainActor
    func setReactionsPresentedDoesNotEmitWhenValueIsUnchanged() {
        let features: Set<MeetingRoomFeature> = [.reactions]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(container: container, enabledFeatures: features)
        assembler.setReactionsPickerPresented(true)
        var emitCount = 0
        let cancellable = assembler.buttonsDidChange.sink { emitCount += 1 }
        assembler.setReactionsPickerPresented(true)
        #expect(emitCount == 0)
        cancellable.cancel()
    }

    @Test("rebuildButtons rebuilds current feature buttons")
    @MainActor
    func rebuildButtonsRebuildsCurrentFeatureButtons() {
        let features: Set<MeetingRoomFeature> = [.chat]
        let container = makeContainer(enabledFeatures: features)
        let assembler = BottomBarButtonsAssembler(
            container: container,
            enabledFeatures: features
        )

        let initialButtons = assembler.buildButtons()
        let rebuiltButtons = assembler.rebuildButtons()

        #expect(rebuiltButtons.count == initialButtons.count)
        #expect(rebuiltButtons.first?.label == initialButtons.first?.label)
    }

    // MARK: - Helpers

    /// Polls until `condition` becomes true or the timeout elapses.
    private func waitUntil(
        timeout: Duration = .seconds(2),
        _ condition: @escaping () -> Bool
    ) async {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while ContinuousClock.now < deadline {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    @Test(arguments: [MeetingRoomFeature.archiving, .captions, .backgroundEffects, .audioEffects])
    @MainActor
    func cleanupReleasesFeatureModelWithoutStateChange(feature: MeetingRoomFeature) {
        let container = makeContainer(enabledFeatures: [feature])
        let assembler = BottomBarButtonsAssembler(container: container, enabledFeatures: [feature])
        let reference = bindLifetimeModel(feature, container: container, assembler: assembler)
        #expect(reference.object != nil)
        assembler.cleanUp()
        #expect(reference.object == nil)
    }

    @Test(arguments: [MeetingRoomFeature.archiving, .captions, .backgroundEffects, .audioEffects])
    @MainActor
    func assemblerDeallocationReleasesFeatureModel(feature: MeetingRoomFeature) {
        let container = makeContainer(enabledFeatures: [feature])
        var assembler: BottomBarButtonsAssembler? = BottomBarButtonsAssembler(
            container: container, enabledFeatures: [feature])
        let reference = bindLifetimeModel(feature, container: container, assembler: assembler!)
        weak var weakAssembler = assembler
        assembler = nil
        #expect(weakAssembler == nil)
        #expect(reference.object == nil)
    }

    @Test(arguments: [MeetingRoomFeature.archiving, .captions, .backgroundEffects, .audioEffects])
    @MainActor
    func replacingFeatureModelReleasesOldModelAndObservesReplacement(feature: MeetingRoomFeature) async {
        let container = makeContainer(enabledFeatures: [feature])
        let assembler = BottomBarButtonsAssembler(container: container, enabledFeatures: [feature])
        let oldReference = bindLifetimeModel(feature, container: container, assembler: assembler)
        var emittedUpdatesCount = 0
        let cancellable = assembler.buttonsDidChange.sink {
            emittedUpdatesCount += 1
        }

        let replacementReference = bindLifetimeModel(feature, container: container, assembler: assembler)
        #expect(oldReference.object == nil)

        updateLifetimeModel(feature, assembler: assembler)
        await waitUntil { emittedUpdatesCount == 1 }

        #expect(replacementReference.object != nil)
        #expect(emittedUpdatesCount == 1)
        cancellable.cancel()
    }

    @MainActor
    private func bindLifetimeModel(
        _ feature: MeetingRoomFeature, container: MeetingRoomSDKContainer, assembler: BottomBarButtonsAssembler
    ) -> FeatureModelWeakReference {
        let reference = FeatureModelWeakReference()
        switch feature {
        case .archiving:
            let (_, model) = container.archivingFactory.makeArchivingButton { _ in }
            assembler.archiveButtonViewModel = model
            reference.object = model
        case .captions:
            let (_, model) = container.captionsFactory.makeCaptionsButton()
            assembler.captionsButtonViewModel = model
            reference.object = model
        case .backgroundEffects:
            let model = container.backgroundEffectFactory.makeViewModel {
                MockVERAPublisher()
            }
            assembler.videoEffectsViewModel = model
            reference.object = model
        case .audioEffects:
            let model = container.audioEffectsFactory.makeMeetingNoiseSuppressionButton().viewModel
            assembler.meetingNoiseSuppressionButtonViewModel = model
            reference.object = model
        default: Issue.record("Unsupported lifetime fixture")
        }
        return reference
    }

    @MainActor
    private func updateLifetimeModel(_ feature: MeetingRoomFeature, assembler: BottomBarButtonsAssembler) {
        switch feature {
        case .archiving:
            assembler.archiveButtonViewModel?.state = .archiving("replacement-archive")
        case .captions:
            assembler.captionsButtonViewModel?.state = .enabled("replacement-captions")
        case .backgroundEffects:
            if let viewModel = assembler.videoEffectsViewModel {
                viewModel.selectEffect(viewModel.selectedEffect == .blurHigh ? .none : .blurHigh)
            } else {
                Issue.record("Missing replacement background effects view model")
            }
        case .audioEffects:
            assembler.meetingNoiseSuppressionButtonViewModel?.state = .enabled
        default:
            Issue.record("Unsupported lifetime fixture")
        }
    }

    @MainActor
    private func makeContainer(
        enabledFeatures: Set<MeetingRoomFeature>
    ) -> MeetingRoomSDKContainer {
        MeetingRoomSDKContainer(
            baseURL: Self.testBaseURL,
            enabledFeatures: enabledFeatures)
    }

    private func makeChatMessage(_ text: String) -> ChatMessage {
        ChatMessage(
            username: "User",
            message: text,
            date: Date()
        )
    }
}

private final class FeatureModelWeakReference {
    weak var object: AnyObject?
}

private final class CapturingControllerStub: ScreenCaptureControlling, @unchecked Sendable {
    let subject = CurrentValueSubject<Bool, Never>(false)

    var isCapturing: AnyPublisher<Bool, Never> { subject.eraseToAnyPublisher() }
    func activate() {}
    func deactivate() {}
    func presentPicker() {}
    func setFrameConsumer(_ consumer: (any ScreenShareFrameConsuming & Sendable)?) {}
}
