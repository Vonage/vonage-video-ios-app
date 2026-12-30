//
//  Created by Vonage on 22/12/26.
//

import Combine
import Foundation
import Testing
import VERADomain

@testable import VERACaptions

@Suite("DefaultCaptionsStatusDataSource notice channel Tests")
struct DefaultCaptionsStatusDataSourceNoticeTests {

    @Test("A current subscriber receives a notified notice")
    func currentSubscriberReceivesNotice() {
        let sut = DefaultCaptionsStatusDataSource()
        var received: CaptionsNotice?
        let cancellable = sut.captionsNotices.sink { received = $0 }

        sut.notify(.restartFailed)

        _ = cancellable
        #expect(received == .restartFailed)
    }

    @Test("A notice sent before subscribing is not replayed to a late subscriber")
    func lateSubscriberDoesNotReceivePastNotice() {
        let sut = DefaultCaptionsStatusDataSource()
        sut.notify(.restartFailed)

        var received: CaptionsNotice?
        let cancellable = sut.captionsNotices.sink { received = $0 }

        _ = cancellable
        #expect(received == nil)
    }
}
