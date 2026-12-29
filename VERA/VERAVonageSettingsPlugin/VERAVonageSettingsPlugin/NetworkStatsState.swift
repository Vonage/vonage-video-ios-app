//
//  Created by Vonage on 12/10/2026.
//

import VERADomain

/// Synchronous domain-value cache and snapshot builder. This is not a synchronization boundary.
/// The collector owns mutation and publishes snapshots on the same callers as before.
struct NetworkStatsState {
    private var lastAudioSend: AudioSendStats?
    private var lastVideoSend: VideoSendStats?
    private var lastPublisherMediaLinkStats: PublisherMediaLinkStats?
    private var lastAudioCodec: String?
    private var lastPublisherName = ""

    private struct SubscriberState {
        var name: String
        var audioReceive: AudioReceiveStats?
        var videoReceive: VideoReceiveStats?
        var mediaLink: SubscriberMediaLinkStats?
        var audioCodec: String?
        var videoCodec: String?
    }

    private var subscribers: [String: SubscriberState] = [:]
    private var subscriberOrder: [String] = []

    var publisherAudioCodec: String? { lastAudioCodec }
    func hasSubscriber(_ id: String) -> Bool { subscribers[id] != nil }
    func subscriberAudioCodec(_ id: String) -> String? { subscribers[id]?.audioCodec }
    func subscriberVideoCodec(_ id: String) -> String? { subscribers[id]?.videoCodec }

    mutating func ensureSubscriber(_ id: String, name: String) {
        if subscribers[id] == nil {
            subscribers[id] = SubscriberState(name: name)
            subscriberOrder.append(id)
        }
    }

    mutating func updatePublisherName(_ name: String) { lastPublisherName = name }
    mutating func updatePublisherAudio(_ value: AudioSendStats) { lastAudioSend = value }
    mutating func updatePublisherVideo(_ value: VideoSendStats) { lastVideoSend = value }
    mutating func updatePublisherMediaLink(_ value: PublisherMediaLinkStats) {
        lastPublisherMediaLinkStats = value
    }
    mutating func updateSubscriberAudio(_ value: AudioReceiveStats, streamId: String) {
        subscribers[streamId]?.audioReceive = value
    }
    mutating func updateSubscriberVideo(_ value: VideoReceiveStats, streamId: String) {
        subscribers[streamId]?.videoReceive = value
    }
    mutating func updateSubscriberMediaLink(_ value: SubscriberMediaLinkStats, streamId: String) {
        subscribers[streamId]?.mediaLink = value
    }

    mutating func reset() {
        lastAudioSend = nil
        lastVideoSend = nil
        lastPublisherMediaLinkStats = nil
        lastAudioCodec = nil
        lastPublisherName = ""
        subscribers.removeAll()
        subscriberOrder.removeAll()
    }

    mutating func removeSubscriber(streamId: String) {
        subscribers.removeValue(forKey: streamId)
        subscriberOrder.removeAll { $0 == streamId }
    }

    mutating func updateSubscriberCodecs(_ codecs: [NetworkStatsCodec], streamId: String) {
        guard var subscriber = subscribers[streamId] else { return }
        for codec in codecs {
            switch codec.kind {
            case "audio": subscriber.audioCodec = codec.name
            case "video": subscriber.videoCodec = codec.name
            default: break
            }
        }

        subscriber.audioReceive = subscriber.audioReceive?.withCodec(subscriber.audioCodec)
        if let existing = subscriber.videoReceive {
            let hasCodec = existing.codec?.isEmpty == false
            subscriber.videoReceive = existing.withCodec(hasCodec ? existing.codec : subscriber.videoCodec)
        }
        subscribers[streamId] = subscriber
    }

    mutating func updatePublisherCodecs(_ codecs: [NetworkStatsCodec]) {
        for codec in codecs where codec.kind == "audio" {
            lastAudioCodec = codec.name
        }

        if let existing = lastAudioSend {
            lastAudioSend = existing.withCodec(lastAudioCodec)
        }
    }

    var snapshot: NetworkMediaStats {
        let perSubscriber = subscriberOrder.compactMap { streamId -> SubscriberMediaStats? in
            guard let state = subscribers[streamId] else { return nil }
            return SubscriberMediaStats(
                subscriberID: streamId,
                subscriberName: state.name,
                receivedAudio: state.audioReceive,
                receivedVideo: state.videoReceive,
                mediaLinkStats: state.mediaLink
            )
        }

        return NetworkMediaStats(
            publisherName: lastPublisherName,
            sentAudio: lastAudioSend,
            sentVideo: lastVideoSend,
            subscriberStats: perSubscriber,
            publisherMediaLinkStats: lastPublisherMediaLinkStats
        )
    }
}

extension AudioSendStats {
    func withCodec(_ codec: String?) -> AudioSendStats {
        AudioSendStats(
            packetsSent: packetsSent,
            packetsLost: packetsLost,
            bytesSent: bytesSent,
            timestamp: timestamp,
            audioCodec: codec,
            startTime: startTime
        )
    }
}

extension AudioReceiveStats {
    func withCodec(_ codec: String?) -> AudioReceiveStats {
        AudioReceiveStats(
            packetsReceived: packetsReceived,
            packetsLost: packetsLost,
            bytesReceived: bytesReceived,
            timestamp: timestamp,
            audioCodec: codec,
            estimatedBandwidth: estimatedBandwidth
        )
    }
}

extension VideoReceiveStats {
    func withCodec(_ codec: String?) -> VideoReceiveStats {
        VideoReceiveStats(
            packetsReceived: packetsReceived,
            packetsLost: packetsLost,
            bytesReceived: bytesReceived,
            timestamp: timestamp,
            width: width,
            height: height,
            decodedFrameRate: decodedFrameRate,
            bitrate: bitrate,
            totalBitrate: totalBitrate,
            codec: codec,
            pauseCount: pauseCount,
            totalPausesDuration: totalPausesDuration,
            freezeCount: freezeCount,
            totalFreezesDuration: totalFreezesDuration
        )
    }
}
