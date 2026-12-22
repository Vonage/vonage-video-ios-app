//
//  Created by Vonage on 8/2/26.
//

import Combine
import Foundation
import VERADomain

public final class DefaultCaptionsStatusDataSource: CaptionsStatusDataSource {
    private let _captionsState = CurrentValueRelay<CaptionsState, Never>(.disabled)
    private let _captionsNotices = EventRelay<CaptionsNotice, Never>()

    public var captionsState: AnyPublisher<CaptionsState, Never> {
        _captionsState.publisher
    }

    public var captionsNotices: AnyPublisher<CaptionsNotice, Never> {
        _captionsNotices.publisher
    }

    public init() {
    }

    public func set(captionsState: CaptionsState) {
        _captionsState.send(captionsState)
    }

    public func notify(_ notice: CaptionsNotice) {
        _captionsNotices.send(notice)
    }

    public func reset() {
        _captionsState.send(.disabled)
    }
}
