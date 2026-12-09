// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

@testable import Cirruscope
import Foundation
import Testing

/// `AppResetTests` covers `AppReset`, which honors the system Settings pane's reset switch once, on the app's next activation.
struct AppResetTests {
    /// A `UserDefaults` suite of the case's own, so the real standard defaults are never touched; removed afterwards.
    private func suite(_ name: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test
    func `A switch that was never turned on does not reset`() {
        let defaults = suite("AppResetTests-never-on")
        defer { defaults.removePersistentDomain(forName: "AppResetTests-never-on") }

        var resets = 0
        AppReset.performIfRequested(using: defaults) { resets += 1 }

        #expect(resets == 0)
    }

    @Test
    func `A switch that is off does not reset`() {
        let defaults = suite("AppResetTests-off")
        defer { defaults.removePersistentDomain(forName: "AppResetTests-off") }
        defaults.set(false, forKey: AppReset.userDefaultsKey)

        var resets = 0
        AppReset.performIfRequested(using: defaults) { resets += 1 }

        #expect(resets == 0)
    }

    @Test
    func `A switch that is on resets once and is off by the time the reset runs`() {
        let defaults = suite("AppResetTests-on")
        defer { defaults.removePersistentDomain(forName: "AppResetTests-on") }
        defaults.set(true, forKey: AppReset.userDefaultsKey)

        var resets = 0
        var keyWhenResetRan: Bool?
        AppReset.performIfRequested(using: defaults) {
            resets += 1
            keyWhenResetRan = defaults.bool(forKey: AppReset.userDefaultsKey)
        }

        #expect(resets == 1)
        // The switch is flipped back before the reset runs, so a reset that dies partway cannot loop on the next activation.
        #expect(keyWhenResetRan == false)
        #expect(defaults.bool(forKey: AppReset.userDefaultsKey) == false)
    }
}
