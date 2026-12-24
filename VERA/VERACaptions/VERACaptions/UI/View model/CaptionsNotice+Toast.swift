//
//  Created by Vonage on 22/12/26.
//

import Foundation
import VERADomain

extension CaptionsNotice {
    /// Maps this notice to the ``ToastItem`` shown to the user.
    var toast: ToastItem {
        switch self {
        case .restartFailed:
            ToastItem(
                message: String(localized: "captions_restart_failed", bundle: .veraCaptions),
                mode: .failure
            )
        }
    }
}
