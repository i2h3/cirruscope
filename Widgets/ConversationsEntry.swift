// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import WidgetKit

/// `ConversationsEntry` is one thing the conversations widget can be drawn as: a list of conversations, or one of the states a list cannot be.
///
/// The states mirror the activity widget's: a widget sits on a Home Screen for days without anybody opening the app behind it, so what it says when it cannot show a list is most of what it ever says, and an empty list and an unreachable server must never look alike.
struct ConversationsEntry: TimelineEntry {
    /// `Content` is what the widget has to draw.
    enum Content: Equatable, Sendable {
        /// `feed` carries rows to draw, which is what a reachable server with Talk conversations produces.
        case feed([ConversationRow])

        /// `empty` is a server that answered with no conversations at all — the design's "No conversations yet", and a success rather than a failure.
        case empty

        /// `notSignedIn` is a widget added before an account was connected, or left behind after a sign-out.
        case notSignedIn

        /// `unavailable` is an instance whose Talk app is absent or switched off, so there is nothing to show and nothing the user can do about it from here.
        case unavailable

        /// `redacted` is the first render and the redacted state the system asks for, which is drawn as bars rather than as text nobody should read as real.
        case redacted
    }

    /// `date` is when WidgetKit should display this entry, which `TimelineEntry` requires.
    let date: Date

    /// `content` is what to draw.
    let content: Content

    /// `fetchedAt` is when the rows in `content` were actually read from the server, which is not `date` for a stale entry and is what the stale footer counts from.
    let fetchedAt: Date?

    /// `isStale` marks rows that were carried over from an earlier fetch because the newest one failed.
    let isStale: Bool

    /// `serverAddress` is the server the rows in `content` came from, which their avatars were cached under, or `nil` where there are no rows or nothing recorded where they came from.
    ///
    /// The entry carries it so that no view has to ask the Keychain: a view is evaluated on every render, once for each row, and a Keychain read each time was most of what a refresh spent.
    let serverAddress: URL?

    /// `accountName` is the login name the rows were fetched as, the other half of the key their avatars were cached under, or `nil` where there are no rows.
    let accountName: String?

    /// `init(date:content:fetchedAt:isStale:serverAddress:accountName:)` builds an entry, defaulting the things only a feed ever carries.
    init(date: Date, content: Content, fetchedAt: Date? = nil, isStale: Bool = false, serverAddress: URL? = nil, accountName: String? = nil) {
        self.date = date
        self.content = content
        self.fetchedAt = fetchedAt
        self.isStale = isStale
        self.serverAddress = serverAddress
        self.accountName = accountName
    }
}
