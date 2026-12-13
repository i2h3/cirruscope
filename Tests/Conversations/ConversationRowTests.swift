// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

@testable import Cirruscope
import Foundation
import Testing

/// `ConversationRowTests` covers what the conversations widget draws from a row: the fields it carries, the one order rows are listed in, and the tap address a row builds.
struct ConversationRowTests {
    private func row(_ id: String, _ name: String, _ secondsSinceEpoch: TimeInterval, unreadCount: Int = 0, hasUnreadMention: Bool = false) -> ConversationRow {
        ConversationRow(conversation: ConversationTransferObject(id: id, name: name, kind: .group, lastActivity: Date(timeIntervalSince1970: secondsSinceEpoch), avatarVersion: "v1"), unreadCount: unreadCount, hasUnreadMention: hasUnreadMention)
    }

    @Test
    func `A row carries its conversation's identity and its unread state`() {
        let row = row("tok3n000", "Design", 1_700_000_300, unreadCount: 4, hasUnreadMention: true)

        #expect(row.id == "tok3n000")
        #expect(row.name == "Design")
        #expect(row.lastActivity == Date(timeIntervalSince1970: 1_700_000_300))
        #expect(row.avatarVersion == "v1")
        #expect(row.unreadCount == 4)
        #expect(row.hasUnreadMention == true)
        #expect(row.lastMessage == nil)
    }

    @Test
    func `A row carries its last message preview when it has one`() {
        let row = ConversationRow(conversation: ConversationTransferObject(id: "tok3n000", name: "Design", kind: .group, lastActivity: Date(timeIntervalSince1970: 100), avatarVersion: "v1"), unreadCount: 0, hasUnreadMention: false, lastMessage: "See you at nine")

        #expect(row.lastMessage == "See you at nine")
    }

    @Test
    func `A preview resolves the message's placeholders to their parameter names`() {
        #expect(ConversationRow.preview(ofMessage: "{user} check the new icons", parameters: ["user": "Alice Adams"]) == "Alice Adams check the new icons")
        #expect(ConversationRow.preview(ofMessage: "See you at nine", parameters: [:]) == "See you at nine")
    }

    @Test
    func `A blank message has no preview`() {
        #expect(ConversationRow.preview(ofMessage: "  ", parameters: [:]) == nil)
        #expect(ConversationRow.preview(ofMessage: "", parameters: ["file": "report.pdf"]) == nil)
    }

    @Test
    func `A row's monogram is its conversation name's initials`() {
        #expect(row("a", "Alice Adams", 100).initials == "AA")
        #expect(row("b", "Design", 100).initials == "D")
    }

    @Test
    func `Rows are ordered most recently active first, by the one order conversation lists share`() {
        let rows = [row("a", "Older", 100), row("b", "Newer", 200)]

        #expect(rows.sortedByActivity().map(\.id) == ["b", "a"])
    }

    @Test
    func `Rows active at the same moment are ordered by name, then token`() {
        let rows = [row("b", "Zebra", 100), row("c", "Alpha", 100), row("a", "Alpha", 100)]

        #expect(rows.sortedByActivity().map(\.id) == ["a", "c", "b"])
    }

    @Test
    func `A row's tap address names its conversation on the app's scheme`() {
        #expect(ConversationWebRoute.deepLink(forToken: "tok3n000")?.absoluteString == "cirruscope://conversation/tok3n000")
    }

    @Test(arguments: ["", "has/slash"])
    func `A token that cannot form a tap address gets none`(token: String) {
        #expect(ConversationWebRoute.deepLink(forToken: token) == nil)
    }

    @Test
    func `The widget body's tap address opens Talk`() {
        #expect(ConversationWebRoute.talkDeepLink?.absoluteString == "cirruscope://talk")
    }
}
