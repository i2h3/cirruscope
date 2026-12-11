// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import Rainmaker

/// `ConversationMessageRow` is one line of the conversation widget, reduced to exactly what a layout draws: who sent the message, what it says, when, and whether the server has since deleted it.
///
/// The text is the message's one-line preview, resolved through the same placeholder rule a conversation's last message uses, so a mention reads as the mentioned person's name rather than as a `{user}` marker.
struct ConversationMessageRow: Identifiable, Hashable, Codable, Sendable {
    /// `id` is what the row is keyed by in a list, which the server's numeric message id provides except for a federated message, where it falls back to the timestamp and actor.
    let id: String

    /// `actor` is the display name of who sent the message, which is empty for a system message and is the first line of the row when it is not.
    let actor: String

    /// `text` is the message as a one-line preview, or `nil` when there is no text to show — a deleted message, whose text the row deliberately does not carry.
    let text: String?

    /// `timestamp` is when the message was sent, which every size renders as a short relative time.
    let timestamp: Date

    /// `isDeleted` is whether the server has deleted the message since it was sent, which the row draws as a placeholder line rather than as text.
    let isDeleted: Bool

    /// `isSystemMessage` is whether the message is a system message, such as "Lena Hoff created the conversation", which the row draws in the dimmer style rather than as a sender's message.
    let isSystemMessage: Bool

    /// `init(id:actor:text:timestamp:isDeleted:isSystemMessage:)` builds a row from its parts.
    init(id: String, actor: String, text: String?, timestamp: Date, isDeleted: Bool = false, isSystemMessage: Bool = false) {
        self.id = id
        self.actor = actor
        self.text = text
        self.timestamp = timestamp
        self.isDeleted = isDeleted
        self.isSystemMessage = isSystemMessage
    }

    /// `init(_:)` prepares one message the server listed for drawing, its placeholders resolved to the parameters' names.
    init(_ message: ChatMessage) {
        self.init(
            id: message.id.map(String.init) ?? "\(message.timestamp.timeIntervalSince1970)-\(message.actorId)",
            actor: message.actorDisplayName,
            text: message.isDeleted ? nil : ConversationRow.preview(ofMessage: message.message, parameters: message.messageParameters.mapValues(\.name)),
            timestamp: message.timestamp,
            isDeleted: message.isDeleted,
            isSystemMessage: message.systemMessage.isEmpty == false
        )
    }
}
