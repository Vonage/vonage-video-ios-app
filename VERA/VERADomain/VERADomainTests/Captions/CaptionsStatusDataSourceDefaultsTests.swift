//
//  Created by Vonage on 22/12/26.
//

import Combine
import Foundation
import Testing
import VERADomain

@Suite("CaptionsStatusDataSource default notice channel")
struct CaptionsStatusDataSourceDefaultsTests {

    @Test("The default captionsNotices publisher completes without emitting")
    func defaultCaptionsNoticesCompletesEmpty() {
        let sut = MinimalCaptionsStatusDataSource()

        var received: [CaptionsNotice] = []
        let cancellable = sut.captionsNotices.sink { received.append($0) }

        _ = cancellable
        #expect(received.isEmpty)
    }

    @Test("The default notify(_:) is a safe no-op")
    func defaultNotifyDoesNothing() {
        let sut = MinimalCaptionsStatusDataSource()

        sut.notify(.restartFailed)

        #expect(sut.resetCallCount == 0)
    }
}

/// Doesn't override `captionsNotices`/`notify(_:)`, to exercise their defaults.
private final class MinimalCaptionsStatusDataSource: CaptionsStatusDataSource, @unchecked Sendable {
    private let subject = CurrentValueSubject<CaptionsState, Never>(.disabled)
    private(set) var resetCallCount = 0

    var captionsState: AnyPublisher<CaptionsState, Never> { subject.eraseToAnyPublisher() }

    func set(captionsState: CaptionsState) {
        subject.send(captionsState)
    }

    func reset() {
        resetCallCount += 1
    }
}
