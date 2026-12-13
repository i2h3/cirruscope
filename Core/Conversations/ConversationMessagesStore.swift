// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import os

/// `ConversationMessagesStore` keeps the last messages a fetch succeeded in reading, per conversation token, so a refresh that fails has something to show instead of nothing.
///
/// Like the conversation feed, it lives in the shared App Group container rather than in a property on a timeline provider, because a widget is redrawn by a process that does not outlive the drawing: the next refresh runs somewhere else entirely and starts with nothing. The point is the widget's stale state — a server that cannot be reached must leave the rows it last had on screen, dimmed and dated, rather than blanking them. Several widget instances can each show a different conversation, which is why the snapshots are keyed by token rather than kept as one.
enum ConversationMessagesStore {
    /// `Snapshot` is one successful fetch of one conversation: the rows it produced, and when it happened.
    struct Snapshot: Codable, Sendable {
        /// `token` is the conversation the rows belong to.
        let token: String

        /// `rows` are the rows that fetch produced, newest first.
        let rows: [ConversationMessageRow]

        /// `fetchedAt` is when the fetch returned, which the stale state renders as how long ago the rows were true.
        let fetchedAt: Date

        /// `serverAddress` is the server the rows were fetched from.
        let serverAddress: URL

        /// `accountName` is the login name the rows were fetched as.
        let accountName: String
    }

    /// `logger` records reads and writes under the `ConversationMessagesStore` category.
    private static let logger = Logger(for: ConversationMessagesStore.self)

    /// `fileName` is what the snapshots are stored as inside the container.
    private static let fileName = "ConversationMessages.json"

    /// `fileURL` is where the snapshots live, at the root of the App Group container.
    private static var fileURL: URL {
        AppGroup.containerURL.appending(component: fileName, directoryHint: .notDirectory)
    }

    /// `save(_:)` records a successful fetch, replacing whatever was saved for the same conversation.
    ///
    /// Failures are logged and swallowed. Nothing a widget draws is worth failing a refresh over, and the consequence of not writing is only that a later failure has no rows to fall back on.
    static func save(_ snapshot: Snapshot) {
        var snapshots = loadAll()
        snapshots[snapshot.token] = snapshot

        write(snapshots)
    }

    /// `load(token:)` is the last successful fetch of the conversation `token` names, or `nil` when there is none to read.
    ///
    /// A snapshot that cannot be decoded is treated as absent rather than as an error: the shape it was written in may have changed between releases, and a widget that has no stale state to show is a far better outcome than one that refuses to draw.
    static func load(token: String) -> Snapshot? {
        loadAll()[token]
    }

    /// `remove(token:)` forgets the saved messages of one conversation, which is what a conversation that answered 404 has coming.
    static func remove(token: String) {
        var snapshots = loadAll()

        guard snapshots.removeValue(forKey: token) != nil else {
            return
        }

        write(snapshots)
    }

    /// `clear()` forgets every saved conversation's messages.
    ///
    /// Every sign-out runs it beside the conversation feed, because these rows name the conversations of the server being signed out of. The widget runs it too whenever the Keychain says nobody is signed in or the server rejects the stored app password, because a timeline already under way during a sign-out can save its rows after the app has cleared them.
    static func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// `loadAll()` is every saved snapshot keyed by its conversation's token, or an empty dictionary when there is nothing readable.
    private static func loadAll() -> [String: Snapshot] {
        guard let data = try? Data(contentsOf: fileURL) else {
            return [:]
        }

        guard let snapshots = try? JSONDecoder().decode([String: Snapshot].self, from: data) else {
            logger.notice("The saved conversation messages could not be decoded and are being ignored")
            return [:]
        }

        return snapshots
    }

    /// `write(_:)` stores the snapshots, replacing whatever was there.
    private static func write(_ snapshots: [String: Snapshot]) {
        do {
            try JSONEncoder().encode(snapshots).write(to: fileURL, options: .atomic)
            logger.debug("Saved message rows for \(snapshots.count, privacy: .public) conversation(s)")
        } catch {
            logger.error("Could not save the conversation messages: \(error.localizedDescription)")
        }
    }
}
