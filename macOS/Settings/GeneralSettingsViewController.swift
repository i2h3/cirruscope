// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Cocoa
import os
import ServiceManagement

/// `GeneralSettingsViewController` is the settings window's General tab: who the account signs in as, with its picture and name, the address of the connected server, which opens it in the browser, the button that logs out, and the switch that has macOS open Cirruscope at login.
class GeneralSettingsViewController: NSViewController {
    /// `avatar` shows the photograph the account uploaded to the server, cut to a circle, or a generic person symbol while there is none.
    @IBOutlet
    var avatar: NSImageView!

    /// `userName` shows the name the server displays for the account, the name it signs in with until the server has been asked, or nothing while nobody is signed in.
    @IBOutlet
    var userName: NSTextField!

    /// `serverAddressButton` shows the connected server's address, or that none is set, and opens that address when clicked.
    @IBOutlet
    var serverAddressButton: NSButton!

    /// `openAtLogin` shows whether macOS opens Cirruscope when the user logs in to the Mac, and changes that when switched.
    @IBOutlet
    var openAtLogin: NSSwitch!

    /// `openAtLoginLabel` is the text beside `openAtLogin`, which has no title of its own.
    @IBOutlet
    var openAtLoginLabel: NSTextField!

    /// `logger` records the general settings tab's activity under the `GeneralSettingsViewController` category.
    private let logger = Logger(for: GeneralSettingsViewController.self)

    override func viewDidLoad() {
        super.viewDidLoad()
        logger.debug("General settings tab loaded")

        // Decorative: the name beside it says whose picture it is.
        avatar.setAccessibilityElement(false)
        avatar.wantsLayer = true

        // A sign-out the app makes on its own leaves the settings window open, and so does signing in again
        // afterwards, so the account is shown again whenever the account store announces either: the account's
        // deletion, the app list the first refresh after a sign-in records, and who the account signs in as.
        NotificationCenter.default.addObserver(self, selector: #selector(accountDidChange), name: .serverAppsDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(accountDidChange), name: .currentUserDidChange, object: nil)
        showAccount()

        // Without it, VoiceOver announces a switch but not what it switches.
        openAtLogin.setAccessibilityTitleUIElement(openAtLoginLabel)

        // The user can change the same setting in System Settings, which announces nothing, so it is read again on the way back from there.
        NotificationCenter.default.addObserver(self, selector: #selector(showOpenAtLogin), name: NSApplication.didBecomeActiveNotification, object: nil)
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        showOpenAtLogin()
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        avatar.layer?.cornerRadius = avatar.bounds.height / 2
    }

    /// `accountDidChange()` shows the account again when the account store announces a change to it.
    @objc
    private func accountDidChange() {
        showAccount()
    }

    /// `showAccount()` shows who the account signs in as and titles `serverAddressButton` with the connected server's address, or says that none is set.
    private func showAccount() {
        let address = AccountStore.shared.serverAddress

        serverAddressButton.title = address?.absoluteString ?? String(localized: "Not set", comment: "Shown in the General settings tab in place of the server address while no server is connected.")
        userName.stringValue = AccountStore.shared.userDisplayName ?? address.flatMap { Keychain.credentials(for: $0)?.user } ?? ""

        if let photo = AccountStore.shared.userPhoto {
            avatar.image = NSImage(cgImage: photo, size: .zero)
            avatar.layer?.masksToBounds = true
        } else {
            avatar.image = NSImage(systemSymbolName: "person.fill", accessibilityDescription: nil)
            avatar.layer?.masksToBounds = false
        }
    }

    /// `showOpenAtLogin()` sets `openAtLogin` to what macOS says about Cirruscope opening at login.
    @objc
    private func showOpenAtLogin() {
        openAtLogin.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    /// `openAtLoginSwitched(_:)` asks macOS to open Cirruscope at login, or to stop doing so, and sends the user to System Settings where only they can allow it.
    @IBAction
    func openAtLoginSwitched(_: Any) {
        let service = SMAppService.mainApp
        let wanted = openAtLogin.state == .on
        var failure: (any Error)?

        do {
            try wanted ? service.register() : service.unregister()
        } catch {
            failure = error
        }

        let outcome = OpenAtLoginOutcome(wanted: wanted, status: service.status)
        logger.notice("Switched opening at login \(wanted ? "on" : "off", privacy: .public): \(String(describing: outcome), privacy: .public), \(failure?.localizedDescription ?? "no error", privacy: .public)")
        showOpenAtLogin()

        switch outcome {
            case .done:
                break

            case .needsApproval:
                SMAppService.openSystemSettingsLoginItems()

            case .refused:
                if let failure {
                    presentError(failure)
                }
        }
    }

    @IBAction
    func openServerAddress(_: Any) {
        guard let url = AccountStore.shared.serverAddress else {
            return
        }

        NSWorkspace.shared.open(url)
    }

    @IBAction
    func logOut(_: Any) {
        (NSApp.delegate as? AppDelegate)?.logOut()
    }
}
