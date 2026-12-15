// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import WidgetKit

/// `NoteEntry` is one thing the single-note widget can be drawn as: the beginning of one note, or one of the states a note cannot be.
struct NoteEntry: TimelineEntry {
    /// `Content` is what the widget has to draw.
    enum Content: Equatable, Sendable {
        /// `note` carries the beginning of the configured note's text when it was just fetched; a stale entry carries none. The title is `noteTitle`, which the header draws.
        case note(body: String?)

        /// `notSignedIn` is a widget added before an account was connected, or left behind after a sign-out.
        case notSignedIn

        /// `unavailable` is an instance whose Notes app is absent or serves too old an API.
        case unavailable

        /// `noteUnavailable` is a configured note that is gone or could not be read, which the server reports as a `404` or as an error in the note itself.
        case noteUnavailable

        /// `chooseNote` is a widget instance no note has been picked for yet.
        case chooseNote

        /// `redacted` is the first render and the redacted state the system asks for.
        case redacted
    }

    /// `date` is when WidgetKit should display this entry, which `TimelineEntry` requires.
    let date: Date

    /// `content` is what to draw.
    let content: Content

    /// `noteID` is the configured note's identifier, which the card's tap opens, or `nil` where none is configured.
    let noteID: Int?

    /// `noteTitle` is the configured note's title, which the header draws, or `nil` where none is configured.
    let noteTitle: String?

    /// `fetchedAt` is when the entry's data was actually read from the server, which is not `date` for a stale entry.
    let fetchedAt: Date?

    /// `isStale` marks data carried over from an earlier fetch because the newest one failed.
    let isStale: Bool

    /// `serverAddress` is the server the data came from, which the tap address is built against, or `nil` where there is none.
    let serverAddress: URL?

    /// `init(date:content:noteID:noteTitle:fetchedAt:isStale:serverAddress:)` builds an entry, defaulting the things only a note ever carries.
    init(date: Date, content: Content, noteID: Int? = nil, noteTitle: String? = nil, fetchedAt: Date? = nil, isStale: Bool = false, serverAddress: URL? = nil) {
        self.date = date
        self.content = content
        self.noteID = noteID
        self.noteTitle = noteTitle
        self.fetchedAt = fetchedAt
        self.isStale = isStale
        self.serverAddress = serverAddress
    }
}
