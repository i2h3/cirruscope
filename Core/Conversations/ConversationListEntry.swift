// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation

/// `ConversationListEntry` is one conversation as the room list reports it, carrying the last message alongside the fields `ConversationTransferObject` snapshots.
///
/// Every field but `lastMessage` mirrors what Rainmaker's `Conversation` decodes, so the two stay interchangeable for the fields they share; `lastMessage` is the one the widget's subtitle draws and the library deliberately leaves out. Whatever else the payload carries is ignored, which is what lets one client read servers running different releases of the Talk app.
struct ConversationListEntry: Decodable, Sendable {
    /// `token` is the opaque token identifying the conversation, which addresses it in every Talk endpoint.
    let token: String

    /// `displayName` is the name to present to the user, as the server resolved it.
    let displayName: String

    /// `type` is what kind of conversation this is, as the server numbers them.
    let type: Int

    /// `avatarVersion` is the server's version marker for the conversation's avatar.
    let avatarVersion: String

    /// `lastActivity` is the moment of the last activity in the conversation, converted from the server's seconds since the Unix epoch.
    let lastActivity: Date

    /// `unreadMessages` is how many chat messages the account has not read yet.
    let unreadMessages: Int

    /// `unreadMention` is whether the account was mentioned among the unread messages.
    let unreadMention: Bool

    /// `lastMessage` is the conversation's last message, when it has one.
    let lastMessage: ConversationLastMessage?

    /// `CodingKeys` are the names the server sends.
    private enum CodingKeys: String, CodingKey {
        case token
        case displayName
        case type
        case avatarVersion
        case lastActivity
        case unreadMessages
        case unreadMention
        case lastMessage
    }

    /// Decodes one conversation from the server's payload, converting `lastActivity` from seconds since the Unix epoch.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        token = try container.decode(String.self, forKey: .token)
        displayName = try container.decode(String.self, forKey: .displayName)
        type = try container.decode(Int.self, forKey: .type)
        avatarVersion = try container.decode(String.self, forKey: .avatarVersion)
        unreadMessages = try container.decode(Int.self, forKey: .unreadMessages)
        unreadMention = try container.decode(Bool.self, forKey: .unreadMention)
        lastMessage = try container.decodeIfPresent(ConversationLastMessage.self, forKey: .lastMessage)

        // Decoding into a `TimeInterval` rather than an integer avoids the trap an out of range value would cause on the platforms where `Int` is only 32 bits wide.
        let secondsSince1970 = try container.decode(TimeInterval.self, forKey: .lastActivity)
        lastActivity = Date(timeIntervalSince1970: secondsSince1970)
    }
}
