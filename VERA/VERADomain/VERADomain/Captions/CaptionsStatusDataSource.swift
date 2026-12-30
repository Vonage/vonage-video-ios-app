//
//  Created by Vonage on 6/2/26.
//

import Combine
import Foundation

public protocol CaptionsStatusDataSource: Sendable {
    var captionsState: AnyPublisher<CaptionsState, Never> { get }

    /// One-shot notices about the captions feature. Does not replay past notices to a
    /// subscriber that joins late.
    var captionsNotices: AnyPublisher<CaptionsNotice, Never> { get }

    func set(captionsState: CaptionsState)
    func notify(_ notice: CaptionsNotice)
    func reset()
}

extension CaptionsStatusDataSource {
    /// Default no-op so conformers that predate the notice channel compile unchanged.
    public var captionsNotices: AnyPublisher<CaptionsNotice, Never> {
        Empty().eraseToAnyPublisher()
    }

    public func notify(_: CaptionsNotice) {
        // No-op default.
    }
}
