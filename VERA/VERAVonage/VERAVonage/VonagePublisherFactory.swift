//
//  Created by Vonage on 15/7/25.
//

import Foundation
import OpenTok
import SwiftUI
import UIKit
import VERACore
import VERADomain

/// Creates configured `VonagePublisher` instances from `PublisherSettings`.
///
/// Encapsulates `OTPublisher` setup (display name, initial audio/video state,
/// and view scale behavior) and wraps it in ``VonagePublisher`` conforming to
/// ``VERAPublisher``.
///
/// - SeeAlso: ``VonagePublisher``, ``VERAPublisher``, ``PublisherSettings``
/// Creates local publishers that render through OpenTok's native view.
///
/// Subclass and override ``makePublisher(_:transformerFactory:initialDimensions:)`` to vary the
/// publisher family; see ``PictureInPictureVonagePublisherFactory``. The composition root picks the
/// concrete factory, so the PiP-vs-native choice is made once rather than branched on a flag.
public class VonagePublisherFactory: PublisherFactory {

    /// Errors that can occur while creating an Vonage publisher.
    enum Error: Swift.Error {
        /// The underlying `OTPublisher` failed to initialize.
        case publisherInitializationFailed
    }

    private let checkCameraAuthorizationStatusUseCase: CheckCameraAuthorizationStatusUseCase
    private let checkMicrophoneAuthorizationStatusUseCase: CheckMicrophoneAuthorizationStatusUseCase

    /// Whether publishers send their audio to the live captions service.
    private let publishCaptions: Bool

    /// This factory returns the specific Vonage audio or video transformers
    lazy var vonageTransformerFactory = VonageTransformerFactory()

    /// Creates a new `VonagePublisherFactory`.
    ///
    /// - Parameter publishCaptions: Pass `true` when the captions feature is enabled, so other
    ///   participants can read this user's captions whether or not the user displays captions.
    public init(
        checkCameraAuthorizationStatusUseCase: CheckCameraAuthorizationStatusUseCase,
        checkMicrophoneAuthorizationStatusUseCase: CheckMicrophoneAuthorizationStatusUseCase,
        publishCaptions: Bool = false
    ) {
        self.checkCameraAuthorizationStatusUseCase = checkCameraAuthorizationStatusUseCase
        self.checkMicrophoneAuthorizationStatusUseCase = checkMicrophoneAuthorizationStatusUseCase
        self.publishCaptions = publishCaptions
    }

    /// Builds a `VERAPublisher` backed by `VonagePublisher`.
    ///
    /// Configures:
    /// - `OTPublisherSettings.name` from `settings.username`
    /// - `publishAudio` and `publishVideo` according to `settings`
    /// - `publishCaptions` according to the factory's captions flag
    /// - `viewScaleBehavior` using ``VideoScaleBehavior/otVideoScaleBehavior``
    ///
    /// The created ``VonagePublisher`` is assigned as the delegate of the underlying
    /// `OTPublisher` to receive Vonage callbacks.
    ///
    /// - Parameter settings: Desired publisher configuration.
    /// - Returns: A configured publisher conforming to ``VERAPublisher``.
    /// - Throws: ``VonagePublisherFactory/Error/publisherInitializationFailed`` if `OTPublisher` could not be created.
    /// - Important: This does not automatically start publishing to the session; attach and start via the session wrapper.
    public func make(_ settings: PublisherSettings) throws -> any VERAPublisher {
        let otPublisher = try makeOTPublisher(settings)
        return wrapPublisher(otPublisher, settings: settings)
    }

    // MARK: - Private helpers

    /// Configures `OTPublisherSettings` and initialises `OTPublisher`.
    /// Does **not** touch UIKit — safe to call from a background thread.
    private func makeOTPublisher(_ settings: PublisherSettings) throws -> OTPublisher {
        let publisherSettings = OTPublisherSettings()
        publisherSettings.name = settings.username
        publisherSettings.allowAudioCaptureWhileMuted = true
        // All OTPublisherSettings properties must be set BEFORE OTPublisher is initialised.
        if let frameRate = settings.advancedSettings?.videoFrameRate?.otFrameRate {
            publisherSettings.cameraFrameRate = frameRate
        }
        if let resolution = settings.advancedSettings?.videoResolution?.otResolution {
            publisherSettings.cameraResolution = resolution
        }
        if let maxAudioBitrate = settings.advancedSettings?.maxAudioBitrate {
            publisherSettings.audioBitrate = maxAudioBitrate
        }
        if let opusDtxEnabled = settings.advancedSettings?.opusDtxEnabled {
            publisherSettings.enableOpusDtx = opusDtxEnabled
        }
        publisherSettings.subscriberAudioFallbackEnabled =
            settings.advancedSettings?.subscriberAudioFallbackEnabled ?? false
        publisherSettings.publisherAudioFallbackEnabled =
            settings.advancedSettings?.publisherAudioFallbackEnabled ?? false
        if let preferredVideoCodecs = settings.advancedSettings?.preferredVideoCodecs?.otCodecPreference {
            publisherSettings.videoCodecPreference = preferredVideoCodecs
        }

        guard let otPublisher = OTPublisher(delegate: nil, settings: publisherSettings) else {
            throw Error.publisherInitializationFailed
        }
        if let degradationPreference = settings.advancedSettings?.degradationPreference?.otDegradationPreference {
            otPublisher.degradationPreference = degradationPreference
        }
        return otPublisher
    }

    /// Wraps an already-initialised `OTPublisher` in `VonagePublisher`.
    /// Accesses `otPublisher.view` (UIKit) — **must** be called on the main thread.
    private func wrapPublisher(_ otPublisher: OTPublisher, settings: PublisherSettings) -> VonagePublisher {
        otPublisher.publishAudio = settings.publishAudio && checkMicrophoneAuthorizationStatusUseCase().isAuthorized
        otPublisher.publishVideo = settings.publishVideo && checkCameraAuthorizationStatusUseCase().isAuthorized
        otPublisher.publishCaptions = publishCaptions
        otPublisher.viewScaleBehavior = settings.scaleBehavior.otVideoScaleBehavior

        if let bitratePreset = settings.advancedSettings?.videoBitratePreset?.otBitratePreset, bitratePreset != .custom
        {
            otPublisher.videoBitratePreset = bitratePreset
        } else if let maxVideoBitrate = settings.advancedSettings?.maxVideoBitrate, maxVideoBitrate > 0 {
            otPublisher.maxVideoBitrate = maxVideoBitrate
        }

        if let degradationPreference = settings.advancedSettings?.degradationPreference?.otDegradationPreference {
            otPublisher.degradationPreference = degradationPreference
        }

        let initialDimensions =
            settings.advancedSettings?.videoResolution?.dimensions
            ?? VideoDimensions.initial

        let publisher = makePublisher(
            otPublisher,
            transformerFactory: vonageTransformerFactory,
            initialDimensions: initialDimensions)
        otPublisher.delegate = publisher
        return publisher
    }

    func makePublisher(
        _ otPublisher: OTPublisher,
        transformerFactory: VERATransformerFactory,
        initialDimensions: CGSize
    ) -> VonagePublisher {
        VonagePublisher(
            publisher: otPublisher,
            transformerFactory: transformerFactory,
            initialDimensions: initialDimensions)
    }
}

/// Creates local publishers that render through the PiP-capable custom renderer.
public final class PictureInPictureVonagePublisherFactory: VonagePublisherFactory {
    override func makePublisher(
        _ otPublisher: OTPublisher,
        transformerFactory: VERATransformerFactory,
        initialDimensions: CGSize
    ) -> VonagePublisher {
        PictureInPictureVonagePublisher(
            publisher: otPublisher,
            transformerFactory: transformerFactory,
            initialDimensions: initialDimensions)
    }
}

/// Maps app `VideoScaleBehavior` to Vonage `OTVideoViewScaleBehavior`.
extension VideoScaleBehavior {
    /// Equivalent `OTVideoViewScaleBehavior` for the current app setting.
    var otVideoScaleBehavior: OTVideoViewScaleBehavior {
        switch self {
        case .fill: return .fill
        case .fit: return .fit
        @unknown default: return .fill
        }
    }
}
