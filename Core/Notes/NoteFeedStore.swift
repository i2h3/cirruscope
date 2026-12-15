// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import os

/// `NoteFeedStore` keeps the last note list a fetch succeeded in reading, so a refresh that fails has something to show instead of nothing.
///
/// It stores summaries only — identifiers, titles, categories, flags and modification times — and never note text, for the reason `ServerNote` gives: the store lives in the shared App Group container an extension can open, and a person's notes are the most private thing this app has any reason to touch.
enum NoteFeedStore {
    /// `Snapshot` is one successful fetch: the note summaries it produced, and when it happened.
    struct Snapshot: Codable, Sendable {
        /// `notes` are the summaries that fetch produced, in the order the server gave them.
        let notes: [NoteTransferObject]

        /// `fetchedAt` is when the fetch returned, which the stale state renders as how long ago the list was true.
        let fetchedAt: Date

        /// `serverAddress` is the server the summaries were fetched from.
        let serverAddress: URL
    }

    /// `logger` records reads and writes under the `NoteFeedStore` category.
    private static let logger = Logger(for: NoteFeedStore.self)

    /// `fileName` is what the snapshot is stored as inside the container.
    private static let fileName = "NoteFeed.json"

    /// `fileURL` is where the snapshot lives, at the root of the App Group container.
    private static var fileURL: URL {
        AppGroup.containerURL.appending(component: fileName, directoryHint: .notDirectory)
    }

    /// `save(notes:fetchedAt:serverAddress:)` records a successful fetch, replacing whatever was there.
    ///
    /// Failures are logged and swallowed: nothing a widget draws is worth failing a refresh over, and the consequence of not writing is only that a later failure has no list to fall back on.
    static func save(notes: [NoteTransferObject], fetchedAt: Date, serverAddress: URL) {
        do {
            try JSONEncoder().encode(Snapshot(notes: notes, fetchedAt: fetchedAt, serverAddress: serverAddress)).write(to: fileURL, options: .atomic)
            logger.debug("Saved \(notes.count, privacy: .public) note summar(ies)")
        } catch {
            logger.error("Could not save the note feed: \(error.localizedDescription)")
        }
    }

    /// `load()` is the last successful fetch, or `nil` when there is none to read or it cannot be decoded.
    static func load() -> Snapshot? {
        guard let data = try? Data(contentsOf: fileURL) else {
            return nil
        }

        guard let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else {
            logger.notice("The saved note feed could not be decoded and is being ignored")
            return nil
        }

        return snapshot
    }

    /// `clear()` forgets the saved feed, on sign-out and whenever the Keychain says nobody is signed in.
    static func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
