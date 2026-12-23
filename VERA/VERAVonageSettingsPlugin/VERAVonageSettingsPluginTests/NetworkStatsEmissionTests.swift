//
//  Created by Vonage on 12/10/2026.
//

import Foundation
import Testing
import VERADomain

@testable import VERAVonageSettingsPlugin

/// Exercises the actual collector subject without constructing publisher/subscriber SDK objects.
@MainActor
@Suite("Network statistics delivery", .timeLimit(.minutes(1)))
struct NetworkStatsEmissionTests {
    @Test("Subscribing replays at once; resets and removals coalesce into one later delivery")
    func coalescesMutationsIntoOneDelivery() async {
        let sut = makeSUT()
        var received: [NetworkMediaStats] = []
        let subscription = sut.statsPublisher.sink { received.append($0) }
        defer { subscription.cancel() }
        #expect(received == [.empty])
        sut.reset()
        sut.reset()
        sut.removeSubscriber(streamId: "unknown")
        #expect(received == [.empty])
        await nextMainLoopPass()
        #expect(received == [.empty, .empty])
    }

    @Test("Removing a subscriber from inside a delivery schedules another, without reentering")
    func removalDuringDeliveryIsNotReentrant() async {
        let sut = makeSUT()
        var count = 0
        var isDelivering = false
        var reentered = false
        var removeOnNextDelivery = false
        let subscription = sut.statsPublisher.sink { _ in
            if isDelivering { reentered = true }
            isDelivering = true
            defer { isDelivering = false }
            count += 1
            if removeOnNextDelivery {
                removeOnNextDelivery = false
                sut.removeSubscriber(streamId: "unknown")
            }
        }
        defer { subscription.cancel() }
        removeOnNextDelivery = true
        sut.reset()
        await nextMainLoopPass()
        await nextMainLoopPass()
        #expect(count == 3)
        #expect(!reentered)
    }

    private func makeSUT() -> NetworkStatsCollector { NetworkStatsCollector() }

    /// Waits until main-queue work enqueued before this call (such as a scheduled delivery) has run.
    private func nextMainLoopPass() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
}
