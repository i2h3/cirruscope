// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import WidgetKit

/// `ConversationMessagesEntry` is one thing the conversation-messages widget can be drawn as: the latest messages of its configured conversation, or one of the states a list of messages cannot be.
///
/// The states mirror the conversations widget's, with one of their own: the configured conversation itself may be gone, which is a different statement from the server being unreachable, and must not be drawn as a stale list of messages.
struct ConversationMessagesEntry: TimelineEntry {
    /// `Content` is what the widget has to draw.
    enum Content: Equatable, Sendable {
        /// `feed` carries message rows to draw, newest first, which is what a reachable server produces.
        case feed([ConversationMessageRow])

        /// `empty` is a conversation that answered with no messages at all — the design's "No messages yet", and a success rather than a failure.
        case empty

        /// `notSignedIn` is a widget left behind after a sign-out, or added before an account was connected.
        case notSignedIn

        /// `unavailable` is an instance whose Talk app is absent or switched off.
        case unavailable

        /// `chooseConversation` is a widget instance no conversation has been picked for yet, which asks for one rather than claiming anything about a conversation.
        case chooseConversation

        /// `noConversation` is a configured conversation the server no longer answers for.
        case noConversation

        /// `redacted` is the first render and the redacted state the system asks for, which is drawn as bars rather than as text nobody should read as real.
        case redacted
    }

    /// `date` is when WidgetKit should display this entry, which `TimelineEntry` requires.
    let date: Date

    /// `content` is what to draw.
    let content: Content

    /// `conversationToken` is the token of the conversation the widget is configured with, which the card's tap opens, or `nil` where none is configured.
    let conversationToken: String?

    /// `conversationName` is the configured conversation's display name, which the header draws, or `nil` where none is configured.
    let conversationName: String?

    /// `fetchedAt` is when the rows in `content` were actually read from the server, which is not `date` for a stale entry and is what the stale footer counts from.
    let fetchedAt: Date?

    /// `isStale` marks rows that were carried over from an earlier fetch because the newest one failed.
    let isStale: Bool

    /// `init(date:content:conversationToken:conversationName:fetchedAt:isStale:)` builds an entry, defaulting the things only a feed ever carries.
    init(date: Date, content: Content, conversationToken: String? = nil, conversationName: String? = nil, fetchedAt: Date? = nil, isStale: Bool = false) {
        self.date = date
        self.content = content
        self.conversationToken = conversationToken
        self.conversationName = conversationName
        self.fetchedAt = fetchedAt
        self.isStale = isStale
    }
}
