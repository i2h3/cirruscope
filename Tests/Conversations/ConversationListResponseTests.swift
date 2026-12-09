// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

@testable import Cirruscope
import Foundation
import Testing

/// `ConversationListResponseTests` covers what the conversations widget reads from the raw room list: the fields a row is built from, and the last message's one-line preview.
struct ConversationListResponseTests {
    private let payload = """
    {"ocs": {"meta": {"status": "ok", "statuscode": 200, "message": null}, "data": [
        {"id": 1, "token": "des1gn00", "type": 2, "displayName": "Design", "avatarVersion": "v1", "lastActivity": 1700000300, "unreadMessages": 3, "unreadMention": false,
         "lastMessage": {"id": 42, "message": "{user} check the new icons", "messageParameters": {"user": {"type": "user", "id": "alice", "name": "Alice Adams"}}}},
        {"id": 2, "token": "al1ce000", "type": 1, "displayName": "Alice Adams", "avatarVersion": "v2", "lastActivity": 1700000200, "unreadMessages": 1, "unreadMention": true,
         "lastMessage": {"id": 41, "message": "See you at nine"}},
        {"id": 3, "token": "bu1ld000", "type": 2, "displayName": "Build & Release", "avatarVersion": "v1", "lastActivity": 1700000100, "unreadMessages": 0, "unreadMention": false},
        {"id": 4, "token": "emptymsg0", "type": 6, "displayName": "Note to self", "avatarVersion": "v1", "lastActivity": 1700000000, "unreadMessages": 0, "unreadMention": false,
         "lastMessage": {"id": 40, "message": "  "}}
    ]}}
    """

    private func decode() throws -> [ConversationListEntry] {
        let envelope = try JSONDecoder().decode(ConversationListResponse.self, from: Data(payload.utf8))

        #expect(envelope.ocs.meta.status == "ok")

        return envelope.ocs.data
    }

    @Test
    func `The list decodes every field a row is built from, ignoring what it does not model`() throws {
        let entries = try decode()

        #expect(entries.count == 4)

        let first = try #require(entries.first)

        #expect(first.token == "des1gn00")
        #expect(first.displayName == "Design")
        #expect(first.type == 2)
        #expect(first.avatarVersion == "v1")
        #expect(first.lastActivity == Date(timeIntervalSince1970: 1_700_000_300))
        #expect(first.unreadMessages == 3)
        #expect(first.unreadMention == false)
    }

    @Test
    func `A conversation without a last message decodes as having none`() throws {
        let entries = try decode()

        #expect(entries[2].lastMessage == nil)
    }

    @Test
    func `A preview resolves the placeholders to their parameter names`() throws {
        let entries = try decode()

        #expect(entries[0].lastMessage?.preview == "Alice Adams check the new icons")
        #expect(entries[1].lastMessage?.preview == "See you at nine")
    }

    @Test
    func `A blank last message has no preview`() throws {
        let entries = try decode()

        #expect(entries[3].lastMessage?.preview == nil)
    }

    @Test
    func `A row built from a list entry carries the last message's preview`() throws {
        let entries = try decode()
        let row = ConversationRow(entries[0])

        #expect(row.id == "des1gn00")
        #expect(row.unreadCount == 3)
        #expect(row.lastMessage == "Alice Adams check the new icons")

        #expect(ConversationRow(entries[2]).lastMessage == nil)
    }
}
