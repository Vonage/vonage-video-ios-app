//
//  Created by Vonage on 19/06/2026.
//

import Combine
import Testing
import VERACommonUI
import VERAReactions
import VERAScreenShare

@testable import VERAMeetingRoomSDK

@Suite("Bottom item presenters tests")
struct BottomItemPresentersTests {

    @Test("Settings presenter exposes metadata and action")
    @MainActor
    func settingsPresenterExposesMetadataAndAction() {
        var didShowSettings = false
        let sut = SettingsBottomItemPresenter {
            didShowSettings = true
        }

        #expect(sut.id == "settings-button")
        #expect(sut.label == String(localized: "Settings"))
        #expect(sut.accessibilityIdentifier != nil)
        #expect(sut.isActive == false)
        #expect(sut.accessory == nil)
        #expect(sut.overflowSelectionBehavior == .dismissBeforeAction)
        if case .gridItem = sut.overflowPresentation {
            #expect(true)
        } else {
            #expect(false)
        }

        sut.performAction()

        #expect(didShowSettings)
    }

    @Test("Feedback presenter exposes metadata and action")
    @MainActor
    func feedbackPresenterExposesMetadataAndAction() {
        var didShowFeedback = false
        let sut = FeedbackBottomItemPresenter {
            didShowFeedback = true
        }

        #expect(sut.id == "feedback-button")
        #expect(sut.label == String(localized: "Feedback"))
        #expect(sut.accessibilityIdentifier == nil)
        #expect(sut.isActive == false)
        #expect(sut.accessory == nil)
        #expect(sut.overflowSelectionBehavior == .dismissBeforeAction)

        sut.performAction()

        #expect(didShowFeedback)
    }

    @Test("Reactions presenter exposes inline and overflow metadata")
    @MainActor
    func reactionsPresenterExposesInlineAndOverflowMetadata() {
        var didShowPicker = false
        let viewModel = EmojiButtonContainerViewModel(
            sendReactionUseCase: SendReactionUseCaseSpy()
        )
        let sut = ReactionsBottomItemPresenter(
            isPickerPresented: true,
            viewModel: viewModel
        ) {
            didShowPicker = true
        }

        #expect(sut.id == "reactions-button")
        #expect(sut.label == String(localized: "Reactions"))
        #expect(sut.accessibilityIdentifier == nil)
        #expect(sut.isActive)
        #expect(sut.accessory == nil)
        #expect(sut.overflowSelectionBehavior == .performActionBeforeDismiss)
        if case .headerContent(let content) = sut.overflowPresentation {
            _ = content()
            #expect(true)
        } else {
            #expect(false)
        }

        sut.performAction()

        #expect(didShowPicker)
    }

    @Test("Screen share presenter exposes metadata and hidden accessory")
    @MainActor
    func screenSharePresenterExposesMetadataAndHiddenAccessory() {
        let controller = ScreenCaptureControllerSpy()
        let sut = ScreenShareBottomItemPresenter(
            extensionId: "com.vonage.test.BroadcastExtension",
            captureController: controller)

        #expect(sut.id == "screen-share-button")
        #expect(sut.label == String(localized: "Share Screen"))
        #expect(sut.accessibilityIdentifier == nil)
        #expect(sut.isActive == false)
        #expect(sut.overflowSelectionBehavior == .performActionBeforeDismiss)
        if ScreenShareAvailability.usesSystemContentPicker {
            #expect(sut.accessory == nil)
        } else {
            #expect(sut.accessory?.placement == .hiddenInteractionLayer)
            _ = sut.accessory?.content()
        }
        if case .gridItem = sut.overflowPresentation {
            #expect(true)
        } else {
            #expect(false)
        }

        sut.performAction()
        #expect(controller.presented == (ScreenShareAvailability.usesSystemContentPicker ? 1 : 0))
    }
}

private final class ScreenCaptureControllerSpy: ScreenCaptureControlling, @unchecked Sendable {
    private(set) var presented = 0

    var isCapturing: AnyPublisher<Bool, Never> { Just(false).eraseToAnyPublisher() }
    func activate() {}
    func deactivate() {}
    func presentPicker() { presented += 1 }
    func setFrameConsumer(_ consumer: (any ScreenShareFrameConsuming & Sendable)?) {}
}

private final class SendReactionUseCaseSpy: SendReactionUseCase {
    func callAsFunction(_ emoji: String) throws {}
}
