// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import WidgetKit

/// `NoteListEntry` is one thing the notes-list widget can be drawn as: a list of note summaries, or one of the states a list cannot be.
struct NoteListEntry: TimelineEntry {
    /// `Content` is what the widget has to draw.
    enum Content: Equatable, Sendable {
        /// `feed` carries note summaries to draw, most recently changed first.
        case feed([NoteTransferObject])

        /// `empty` is a server that answered with no notes in the configured category — a success rather than a failure.
        case empty

        /// `notSignedIn` is a widget added before an account was connected, or left behind after a sign-out.
        case notSignedIn

        /// `unavailable` is an instance whose Notes app is absent or too old.
        case unavailable

        /// `redacted` is the first render and the redacted state the system asks for.
        case redacted
    }

    /// `date` is when WidgetKit should display this entry, which `TimelineEntry` requires.
    let date: Date

    /// `content` is what to draw.
    let content: Content

    /// `category` is the category this instance lists, or `nil` for all notes.
    let category: String?

    /// `fetchedAt` is when the rows in `content` were actually read from the server, which is not `date` for a stale entry.
    let fetchedAt: Date?

    /// `isStale` marks rows carried over from an earlier fetch because the newest one failed.
    let isStale: Bool

    /// `serverAddress` is the server the rows came from, which row taps are built against, or `nil` where there are none.
    let serverAddress: URL?

    /// `init(date:content:category:fetchedAt:isStale:serverAddress:)` builds an entry, defaulting the things only a feed ever carries.
    init(date: Date, content: Content, category: String? = nil, fetchedAt: Date? = nil, isStale: Bool = false, serverAddress: URL? = nil) {
        self.date = date
        self.content = content
        self.category = category
        self.fetchedAt = fetchedAt
        self.isStale = isStale
        self.serverAddress = serverAddress
    }
}
