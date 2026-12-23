//
//  Created by Vonage on 22/2/26.
//

import Combine
import Foundation
import OpenTok
import VERADomain
import VERAVonage

/// Collects network statistics from Vonage SDK delegates and publishes aggregated domain models.
///
/// `NetworkStatsCollector` conforms to both `OTPublisherKitNetworkStatsDelegate` (send stats),
/// `OTSubscriberKitNetworkStatsDelegate` (receive stats), and the media link stats delegates
/// for transport-level metrics. It maps SDK types into ``NetworkMediaStats`` and publishes
/// updates through a Combine publisher.
///
/// ## Usage
///
/// Assign this object as the `networkStatsDelegate`
/// on both the publisher and each subscriber. When stats are enabled it accumulates
/// the latest send/receive snapshots per subscriber and merges them into a single
/// ``NetworkMediaStats`` emission.
///
/// - SeeAlso: ``VonageCall``, ``NetworkStatsProvider``
@MainActor
public final class NetworkStatsCollector: NSObject, StatsCollector {

    // MARK: - Publishers

    private let subject = CurrentValueSubject<NetworkMediaStats, Never>(.empty)

    /// A publisher that emits the latest aggregated network stats snapshot.
    public var statsPublisher: AnyPublisher<NetworkMediaStats, Never> {
        subject.eraseToAnyPublisher()
    }

    /// Holds domain values only; SDK mapping, requests and synchronous emission stay here.
    nonisolated private let storage: NetworkStatsStorage
    private var subscribers: [String: OTSubscriberKit] = [:]

    public override init() {
        storage = NetworkStatsStorage()
        super.init()
        storage.setHandler { [weak self] snapshot, retryIDs in
            guard let self else { return }
            self.subject.send(snapshot)
            for id in retryIDs {
                if let subscriber = self.subscribers[id] { self.requestRtcStats(from: subscriber) }
            }
        }
    }

    // MARK: - Reset

    /// Clears all cached stats and emits ``NetworkMediaStats/empty``.
    public func reset() {
        subscribers.removeAll()
        storage.reset()
    }

    // MARK: - Subscriber Removal

    /// Removes all cached stats for one remote stream that has ended.
    ///
    /// Other streams from the same connection, such as a camera alongside a screen share, are unaffected.
    ///
    /// - Parameter streamId: The stream ID of the subscriber to remove.
    public func removeSubscriber(streamId: String) {
        subscribers[streamId] = nil
        storage.removeSubscriber(streamId: streamId)
    }

    // MARK: - RTC Stats Requests

    /// Requests a fresh RTC stats report from the publisher.
    ///
    /// The result arrives asynchronously via the ``publisher(_:rtcStatsReport:)`` delegate method.
    public func requestRtcStats(from publisher: OTPublisherKit) {
        storage.registerPublisher(ObjectIdentifier(publisher))
        publisher.rtcStatsReportDelegate = self
        publisher.getRtcStatsReport()
    }

    /// Requests a fresh RTC stats report from a subscriber.
    ///
    /// The result arrives asynchronously via the ``subscriber(_:rtcStatsReport:)`` delegate method.
    public func requestRtcStats(from subscriber: OTSubscriberKit) {
        let id = streamId(for: subscriber)
        subscribers[id] = subscriber
        storage.registerSubscriber(ObjectIdentifier(subscriber), streamId: id)
        subscriber.rtcStatsReportDelegate = self
        var error: OTError?
        subscriber.getRtcStatsReport(&error)
    }

    // MARK: - OTPublisherKitNetworkStatsDelegate

    /// Handles video send statistics updates from the publisher.
    nonisolated public func publisher(
        _ publisher: OTPublisherKit,
        videoNetworkStatsUpdated stats: [OTPublisherKitVideoNetworkStats]
    ) {
        guard let first = stats.first else { return }
        let name = publisher.name ?? ""
        let layers = mergedVideoLayers(from: stats)
        let primaryLayer = first.videoLayers.first
        let sendStats = VideoSendStats(
            packetsSent: first.videoPacketsSent,
            packetsLost: first.videoPacketsLost,
            bytesSent: first.videoBytesSent,
            timestamp: first.timestamp,
            videoCodec: primaryLayer?.codec ?? layers.first?.codec,
            videoFrameRate: primaryLayer?.encodedFrameRate ?? layers.first?.encodedFrameRate ?? 0,
            startTime: first.startTime,
            videoLayers: layers
        )
        storage.update(source: ObjectIdentifier(publisher)) { state, _ in
            state.updatePublisherName(name)
            state.updatePublisherVideo(sendStats)
        }
    }

    /// Handles audio send statistics updates from the publisher.
    nonisolated public func publisher(
        _ publisher: OTPublisherKit,
        audioNetworkStatsUpdated stats: [OTPublisherKitAudioNetworkStats]
    ) {
        guard let first = stats.first else { return }
        let sendStats = AudioSendStats(
            packetsSent: first.audioPacketsSent,
            packetsLost: first.audioPacketsLost,
            bytesSent: first.audioBytesSent,
            timestamp: first.timestamp,
            startTime: first.startTime
        )
        storage.update(source: ObjectIdentifier(publisher)) { state, _ in
            state.updatePublisherAudio(sendStats.withCodec(state.publisherAudioCodec))
        }
    }

    // MARK: - Publisher Media Link Stats

    /// Handles publisher media link stats with transport-level metrics.
    nonisolated public func publisher(
        _ publisher: OTPublisherKit,
        mediaLinkStatsUpdated mediaLinkStats: [OTPublisherKitMediaLinkStats]
    ) {
        guard let first = mediaLinkStats.first else { return }
        let linkStats = PublisherMediaLinkStats(transport: mapTransport(first.transport))
        storage.update(source: ObjectIdentifier(publisher)) { state, _ in
            state.updatePublisherMediaLink(linkStats)
        }
    }

    // MARK: - OTSubscriberKitNetworkStatsDelegate

    /// Handles video receive statistics updates from a subscriber.
    nonisolated public func subscriber(
        _ subscriber: OTSubscriberKit,
        videoNetworkStatsUpdated stats: OTSubscriberKitVideoNetworkStats
    ) {
        let streamId = streamId(for: subscriber)
        let name = subscriber.stream?.name ?? ""
        let sdkCodec = (stats.codec?.isEmpty == false) ? stats.codec : nil
        let receiveStats = VideoReceiveStats(
            packetsReceived: UInt64(stats.videoPacketsReceived),
            packetsLost: UInt64(stats.videoPacketsLost),
            bytesReceived: UInt64(stats.videoBytesReceived),
            timestamp: stats.timestamp,
            width: stats.width,
            height: stats.height,
            decodedFrameRate: stats.decodedFrameRate,
            bitrate: stats.bitrate,
            totalBitrate: stats.totalBitrate,
            codec: sdkCodec,
            pauseCount: stats.pauseCount,
            totalPausesDuration: stats.totalPausesDuration,
            freezeCount: stats.freezeCount,
            totalFreezesDuration: stats.totalFreezesDuration
        )
        storage.update(source: ObjectIdentifier(subscriber), streamId: streamId) { state, retryIDs in
            state.ensureSubscriber(streamId, name: name)
            let videoCodec = sdkCodec ?? state.subscriberVideoCodec(streamId)

            // Re-request RTC stats until the video codec is resolved.
            if videoCodec == nil {
                retryIDs.insert(streamId)
            }
            state.updateSubscriberVideo(receiveStats.withCodec(videoCodec), streamId: streamId)
        }
    }

    /// Handles audio receive statistics updates from a subscriber.
    nonisolated public func subscriber(
        _ subscriber: OTSubscriberKit,
        audioNetworkStatsUpdated stats: OTSubscriberKitAudioNetworkStats
    ) {
        let streamId = streamId(for: subscriber)
        let name = subscriber.stream?.name ?? ""
        let receiveStats = AudioReceiveStats(
            packetsReceived: Int64(stats.audioPacketsReceived),
            packetsLost: Int64(stats.audioPacketsLost),
            bytesReceived: Int64(stats.audioBytesReceived),
            timestamp: stats.timestamp
        )
        storage.update(source: ObjectIdentifier(subscriber), streamId: streamId) { state, retryIDs in
            state.ensureSubscriber(streamId, name: name)
            let audioCodec = state.subscriberAudioCodec(streamId)

            // Re-request RTC stats until the audio codec is resolved.
            if audioCodec == nil {
                retryIDs.insert(streamId)
            }
            state.updateSubscriberAudio(receiveStats.withCodec(audioCodec), streamId: streamId)
        }
    }

    // MARK: - Subscriber Media Link Stats

    /// Handles subscriber media link stats with transport and degradation metrics.
    nonisolated public func subscriber(
        _ subscriber: OTSubscriberKit,
        mediaLinkStatsUpdated mediaLinkStats: OTSubscriberKitMediaLinkStats
    ) {
        let streamId = streamId(for: subscriber)
        let name = subscriber.stream?.name ?? ""
        let linkStats = SubscriberMediaLinkStats(
            transport: mapTransport(mediaLinkStats.transport),
            remotePublisherTransport: mapTransport(mediaLinkStats.remotePublisherTransport),
            networkDegradationSource: mapDegradationSource(mediaLinkStats.networkDegradationSource)
        )
        storage.update(source: ObjectIdentifier(subscriber), streamId: streamId) { state, _ in
            state.ensureSubscriber(streamId, name: name)
            state.updateSubscriberMediaLink(linkStats, streamId: streamId)
        }
    }

    // MARK: - OTPublisherKitRtcStatsReportDelegate

    /// Handles RTC stats report from the publisher to extract audio codec.
    nonisolated public func publisher(_ publisher: OTPublisherKit, rtcStatsReport stats: [OTPublisherRtcStats]) {
        let reports = stats.compactMap { NetworkStatsCodecReport.parse($0.jsonArrayOfReports, direction: .outbound) }
        guard !reports.isEmpty else { return }
        storage.update(source: ObjectIdentifier(publisher)) { state, _ in
            for codecs in reports { state.updatePublisherCodecs(codecs) }
        }
    }

    // MARK: - OTSubscriberKitRtcStatsReportDelegate

    /// Handles RTC stats report from a subscriber to extract audio and video codecs.
    nonisolated public func subscriber(_ subscriber: OTSubscriberKit, rtcStatsReport jsonArrayString: String) {
        guard let codecs = NetworkStatsCodecReport.parse(jsonArrayString, direction: .inbound) else { return }
        let streamId = streamId(for: subscriber)
        storage.update(source: ObjectIdentifier(subscriber), streamId: streamId) { state, _ in
            state.updateSubscriberCodecs(codecs, streamId: streamId)
        }
    }

    // MARK: - Private Helpers

    nonisolated private func streamId(for subscriber: OTSubscriberKit) -> String {
        subscriber.stream?.streamId ?? ""
    }

    nonisolated private func mapTransport(_ transport: OTTransportStats) -> TransportStats {
        TransportStats(
            connectionEstimatedBandwidth: transport.connectionEstimatedBandwidth,
            networkCondition: mapNetworkCondition(transport.networkCondition),
            networkConditionReason: mapConditionReason(transport.networkConditionReason)
        )
    }

    nonisolated private func mapNetworkCondition(_ condition: OTNetworkCondition) -> NetworkCondition {
        switch condition {
        case .critical: .critical
        case .warning: .warning
        case .fair: .fair
        case .good: .good
        case .excellent: .excellent
        default: .unknown
        }
    }

    nonisolated private func mapConditionReason(_ reason: OTNetworkReason) -> NetworkConditionReason {
        switch reason {
        case .bandwidth: .bandwidth
        case .packetLoss: .packetLoss
        case .networkConditionChange: .networkConditionChange
        default: .none
        }
    }

    nonisolated private func mapDegradationSource(_ source: OTNetworkDegradationSource) -> NetworkDegradationSource {
        switch source {
        case .local: .local
        case .remote: .remote
        case .bothOrUnclear: .bothOrUnclear
        default: .unknown
        }
    }

    nonisolated private func mapQualityLimitation(
        _ reason: OTPublisherVideoEventReason
    ) -> QualityLimitationReason {
        switch reason {
        case .qualityDegradationBandwidth: .bandwidth
        case .qualityDegradationCPU: .cpu
        case .codecChange: .codec
        case .resolutionChange: .resolution
        default: .none
        }
    }

    private struct VideoLayerKey: Hashable {
        let width: Int32
        let height: Int32
        let scalabilityMode: String
    }

    nonisolated private func mergedVideoLayers(
        from stats: [OTPublisherKitVideoNetworkStats]
    ) -> [VideoLayerStats] {
        var layersByKey: [VideoLayerKey: (timestamp: Double, layer: VideoLayerStats)] = [:]

        for videoStats in stats {
            for layer in videoStats.videoLayers {
                let key = VideoLayerKey(
                    width: layer.width,
                    height: layer.height,
                    scalabilityMode: layer.scalabilityMode ?? ""
                )
                if let existing = layersByKey[key], existing.timestamp > videoStats.timestamp {
                    continue
                }
                layersByKey[key] = (
                    videoStats.timestamp,
                    VideoLayerStats(
                        width: layer.width,
                        height: layer.height,
                        encodedFrameRate: layer.encodedFrameRate,
                        bitrate: layer.bitrate,
                        totalBitrate: layer.totalBitrate,
                        codec: layer.codec,
                        scalabilityMode: layer.scalabilityMode,
                        qualityLimitationReason: mapQualityLimitation(layer.qualityLimitationReason)
                    )
                )
            }
        }

        return layersByKey.values.map(\.layer).sorted {
            let lhsPixels = Int64($0.width) * Int64($0.height)
            let rhsPixels = Int64($1.width) * Int64($1.height)
            if lhsPixels != rhsPixels {
                return lhsPixels < rhsPixels
            }
            return ($0.scalabilityMode ?? "") < ($1.scalabilityMode ?? "")
        }
    }

}
