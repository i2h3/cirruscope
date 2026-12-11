// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

@testable import Cirruscope
import Foundation
import Testing

/// `ServerNotificationTalkMessageTests` covers the one question `ServerNotificationDispatcher` asks of a fetched notification list before asking the widgets to redraw: whether it contains a notification the Talk app raised.
struct ServerNotificationTalkMessageTests {
    @Test
    func `A notification raised by the Talk app counts as a Talk message`() {
        #expect(ServerNotificationDispatcher.includesTalkMessage([ServerNotificationFixture.item(1, app: "spreed")]) == true)
    }

    @Test
    func `A notification raised by another app does not`() {
        #expect(ServerNotificationDispatcher.includesTalkMessage([ServerNotificationFixture.item(1, app: "files")]) == false)
    }

    @Test
    func `A Talk notification among others is enough`() {
        let mixed = [
            ServerNotificationFixture.item(1, app: "files"),
            ServerNotificationFixture.item(2, app: "spreed"),
        ]

        #expect(ServerNotificationDispatcher.includesTalkMessage(mixed) == true)
    }

    @Test
    func `An empty list has no Talk message in it`() {
        #expect(ServerNotificationDispatcher.includesTalkMessage([]) == false)
    }
}
