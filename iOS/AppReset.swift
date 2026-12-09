// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import os

/// The full-app-reset switch in the app's pane of the system Settings app, which the app honors once, on its next activation.
///
/// The Settings bundle can only write a `UserDefaults` key, so the switch writes `userDefaultsKey` and this type is what reads it back. The key must stay identical to the one in `iOS/Settings.bundle/Root.plist`.
enum AppReset {
    /// The `UserDefaults` key the Settings pane's "Reset app" switch writes.
    static let userDefaultsKey = "reset_app_on_activation"

    /// Records the switch being honored under the `AppReset` category.
    private static let logger = Logger(for: AppReset.self)

    /// Perform `reset` when the switch is on, flipping the switch back to off before `reset` runs, so a reset that dies partway cannot loop on the next activation.
    static func performIfRequested(using defaults: UserDefaults, reset: () -> Void) {
        guard defaults.bool(forKey: userDefaultsKey) else {
            return
        }

        logger.notice("The reset switch in the system Settings is on; turning it off and resetting the app")
        defaults.set(false, forKey: userDefaultsKey)
        reset()
    }
}
