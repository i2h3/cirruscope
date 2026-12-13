// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

@testable import Cirruscope
import Foundation
import Testing

/// `ConversationMessageRowTests` covers what the conversation-messages widget draws from a message row: the fields it carries, the deleted flag that swaps the text for a placeholder, and that a row survives the trip through the store it is saved in.
struct ConversationMessageRowTests {
    @Test
    func `A row carries its message's identity, actor, text and time`() {
        let row = ConversationMessageRow(id: "101", actor: "Anja Kranz", text: "See you at nine", timestamp: Date(timeIntervalSince1970: 1_700_000_300))

        #expect(row.id == "101")
        #expect(row.actor == "Anja Kranz")
        #expect(row.text == "See you at nine")
        #expect(row.timestamp == Date(timeIntervalSince1970: 1_700_000_300))
        #expect(row.isDeleted == false)
    }

    @Test
    func `A deleted row carries no text`() {
        let row = ConversationMessageRow(id: "98", actor: "Anja Kranz", text: nil, timestamp: Date(timeIntervalSince1970: 100), isDeleted: true)

        #expect(row.isDeleted == true)
        #expect(row.text == nil)
    }

    @Test
    func `A system message carries no actor and is marked as one`() {
        let row = ConversationMessageRow(id: "99", actor: "", text: "Lena Hoff created the conversation", timestamp: Date(timeIntervalSince1970: 100), isSystemMessage: true)

        #expect(row.actor.isEmpty)
        #expect(row.isSystemMessage == true)
        #expect(row.isDeleted == false)
    }

    @Test
    func `A plain message is not marked as a system message`() {
        let row = ConversationMessageRow(id: "101", actor: "Anja Kranz", text: "See you at nine", timestamp: Date(timeIntervalSince1970: 100))

        #expect(row.isSystemMessage == false)
    }

    @Test
    func `A row survives being encoded and decoded for the store`() throws {
        let row = ConversationMessageRow(id: "101", actor: "Anja Kranz", text: "See you at nine", timestamp: Date(timeIntervalSince1970: 1_700_000_300))

        let decoded = try JSONDecoder().decode(ConversationMessageRow.self, from: JSONEncoder().encode(row))

        #expect(decoded == row)
    }
}
