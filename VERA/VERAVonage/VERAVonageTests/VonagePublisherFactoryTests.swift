//
//  Created by Vonage on 14/7/26.
//

import Foundation
import OpenTok
import Testing
import VERADomain

@testable import VERAVonage

@Suite("VonagePublisherFactory tests")
@MainActor
struct VonagePublisherFactoryTests {

    private func makeBaseFactory(publishCaptions: Bool = false) -> VonagePublisherFactory {
        VonagePublisherFactory(
            checkCameraAuthorizationStatusUseCase: DefaultCheckCameraAuthorizationStatusUseCase(),
            checkMicrophoneAuthorizationStatusUseCase: DefaultCheckMicrophoneAuthorizationStatusUseCase(),
            publishCaptions: publishCaptions)
    }

    private func makePiPFactory(publishCaptions: Bool = false) -> PictureInPictureVonagePublisherFactory {
        PictureInPictureVonagePublisherFactory(
            checkCameraAuthorizationStatusUseCase: DefaultCheckCameraAuthorizationStatusUseCase(),
            checkMicrophoneAuthorizationStatusUseCase: DefaultCheckMicrophoneAuthorizationStatusUseCase(),
            publishCaptions: publishCaptions)
    }

    @Test("Base factory makes a native (non-PiP) publisher")
    func baseFactoryMakesNative() throws {
        let publisher = try makeBaseFactory().make(PublisherSettings())

        #expect(publisher is VonagePublisher)
        #expect(!(publisher is PictureInPictureVonagePublisher))
    }

    @Test("PiP factory makes a PiP-capable publisher")
    func pipFactoryMakesPiP() throws {
        let publisher = try makePiPFactory().make(PublisherSettings())

        #expect(publisher is PictureInPictureVonagePublisher)
    }

    @Test("Factory honors publisher settings")
    func factoryHonorsSettings() throws {
        let settings = PublisherSettings(username: "Zaphod", publishAudio: false, publishVideo: false)
        let publisher = try makeBaseFactory().make(settings)

        #expect(publisher is VonagePublisher)
    }

    @Test("Publishers publish captions when the captions feature is enabled", arguments: [true, false])
    func factoryPublishesCaptionsWhenEnabled(isPictureInPicture: Bool) throws {
        let factory =
            isPictureInPicture ? makePiPFactory(publishCaptions: true) : makeBaseFactory(publishCaptions: true)
        let publisher = try #require(try factory.make(PublisherSettings()) as? VonagePublisher)

        #expect(publisher.otPublisher.publishCaptions)
    }

    @Test("Publishers do not publish captions unless the factory is told to")
    func factoryDoesNotPublishCaptionsByDefault() throws {
        let factory = VonagePublisherFactory(
            checkCameraAuthorizationStatusUseCase: DefaultCheckCameraAuthorizationStatusUseCase(),
            checkMicrophoneAuthorizationStatusUseCase: DefaultCheckMicrophoneAuthorizationStatusUseCase())
        let publisher = try #require(try factory.make(PublisherSettings()) as? VonagePublisher)

        #expect(!publisher.otPublisher.publishCaptions)
    }
}
