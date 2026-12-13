// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import Rainmaker

/// `ConversationRow` is one line of the conversations widget, reduced to exactly what a layout draws: the conversation itself, what the server last reported as unread in it, and its last message as a preview line.
///
/// The unread count and the mention flag live here and deliberately not on `ConversationTransferObject`: what reads that one is Spotlight, which is not re-donated when a message arrives, so a stored count there would be confidently wrong for as long as nobody opens Talk. The widget fetches its own list on every refresh, so a count it draws is only ever as old as that fetch.
struct ConversationRow: Identifiable, Hashable, Codable, Sendable {
    /// `conversation` is the conversation this row is about.
    let conversation: ConversationTransferObject

    /// `unreadCount` is how many messages the server reports as unread in the conversation, which the avatar's badge shows unless there is a mention.
    let unreadCount: Int

    /// `hasUnreadMention` is whether the account was mentioned among the unread messages, which the badge shows as an @ instead of the count.
    let hasUnreadMention: Bool

    /// `lastMessage` is the conversation's last message as a one-line preview, or `nil` when it has none to show.
    let lastMessage: String?

    /// `id` is the conversation's token, which is what the row's tap address and its avatar are keyed by.
    var id: String {
        conversation.id
    }

    /// `name` is the conversation's display name, the one line every size draws.
    var name: String {
        conversation.name
    }

    /// `lastActivity` is when something last happened in the conversation, which every size renders as a short relative time.
    var lastActivity: Date {
        conversation.lastActivity
    }

    /// `avatarVersion` is the server's marker for the conversation's picture, part of the key the cached picture is stored under.
    var avatarVersion: String {
        conversation.avatarVersion
    }

    /// `initials` is the monogram drawn in the avatar circle until a picture is cached, sharing the rule an actor's initials follow.
    var initials: String {
        ActivityRow.initials(forDisplayName: name)
    }

    /// `init(conversation:unreadCount:hasUnreadMention:lastMessage:)` builds a row from its parts.
    init(conversation: ConversationTransferObject, unreadCount: Int, hasUnreadMention: Bool, lastMessage: String? = nil) {
        self.conversation = conversation
        self.unreadCount = unreadCount
        self.hasUnreadMention = hasUnreadMention
        self.lastMessage = lastMessage
    }

    /// `init(_:)` prepares one conversation the server listed for drawing, its last message as the preview line.
    init(_ conversation: Conversation) {
        let lastMessage = conversation.lastMessage

        self.init(
            conversation: ConversationTransferObject(id: conversation.token, name: conversation.displayName, kind: ConversationKind.of(conversation.type), lastActivity: conversation.lastActivity, avatarVersion: conversation.avatarVersion),
            unreadCount: conversation.unreadMessages,
            hasUnreadMention: conversation.unreadMention,
            lastMessage: Self.preview(ofMessage: lastMessage?.message ?? "", parameters: lastMessage?.messageParameters.mapValues(\.name) ?? [:])
        )
    }

    /// `preview(ofMessage:parameters:)` is one message as the one-line preview under a conversation's name: its text with each `{placeholder}` marker resolved to the parameter's display name, or `nil` when there is no text to show.
    static func preview(ofMessage message: String, parameters: [String: String]) -> String? {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)

        guard trimmed.isEmpty == false else {
            return nil
        }

        var text = trimmed

        for (placeholder, name) in parameters {
            text = text.replacingOccurrences(of: "{\(placeholder)}", with: name)
        }

        return text
    }
}

extension Collection<ConversationRow> {
    /// `sortedByActivity()` is these rows most recently active first, in the one order every conversation list is shown in, which `ConversationTransferObject`'s own `sortedByActivity()` defines.
    func sortedByActivity() -> [ConversationRow] {
        let rowByID = Dictionary(uniqueKeysWithValues: map { ($0.id, $0) })

        return map(\.conversation).sortedByActivity().compactMap { rowByID[$0.id] }
    }
}
