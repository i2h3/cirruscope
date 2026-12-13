// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import WidgetKit

/// `UnreadMessagesEntry` is one thing the unread-messages widget can be drawn as: the account's unread totals, or one of the states a total cannot be.
struct UnreadMessagesEntry: TimelineEntry {
    /// `Content` is what the widget has to draw.
    enum Content: Equatable, Sendable {
        /// `counts` carries the account's totals across all its conversations: how many messages are unread, and in how many of them the account was mentioned. Both zero is the "No unread messages" state, a success rather than a failure.
        case counts(unread: Int, mentions: Int)

        /// `notSignedIn` is a widget added before an account was connected, or left behind after a sign-out.
        case notSignedIn

        /// `unavailable` is an instance whose Talk app is absent or switched off.
        case unavailable

        /// `redacted` is the first render and the redacted state the system asks for, which is drawn as bars rather than as numbers nobody should read as real.
        case redacted
    }

    /// `date` is when WidgetKit should display this entry, which `TimelineEntry` requires.
    let date: Date

    /// `content` is what to draw.
    let content: Content

    /// `fetchedAt` is when the totals in `content` were actually read from the server, which is not `date` for a stale entry and is what the stale footer counts from.
    let fetchedAt: Date?

    /// `isStale` marks totals that were carried over from an earlier fetch because the newest one failed.
    let isStale: Bool

    /// `init(date:content:fetchedAt:isStale:)` builds an entry, defaulting the things only a fresh fetch carries.
    init(date: Date, content: Content, fetchedAt: Date? = nil, isStale: Bool = false) {
        self.date = date
        self.content = content
        self.fetchedAt = fetchedAt
        self.isStale = isStale
    }
}
