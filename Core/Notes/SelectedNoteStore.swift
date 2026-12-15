// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import os

/// `SelectedNoteStore` keeps the metadata of the one note a single-note widget instance is configured with, keyed by that note's identifier, so a refresh that cannot reach the server still knows which note the card is about.
///
/// Like `NoteFeedStore`, it never stores note text: the stale state shows the title and when it was last read, not the body.
enum SelectedNoteStore {
    /// `Snapshot` is one successful fetch of one configured note's metadata.
    struct Snapshot: Codable, Sendable {
        /// `note` is the configured note's summary.
        let note: NoteTransferObject

        /// `fetchedAt` is when that summary was read, which the stale state renders as how long ago it was true.
        let fetchedAt: Date

        /// `serverAddress` is the server the summary was fetched from.
        let serverAddress: URL
    }

    /// `logger` records reads and writes under the `SelectedNoteStore` category.
    private static let logger = Logger(for: SelectedNoteStore.self)

    /// `filePrefix` is what every per-note snapshot file starts with inside the container.
    private static let filePrefix = "SelectedNote-"

    /// `fileName` is what `id`'s snapshot is stored as inside the container.
    private static let fileSuffix = ".json"

    /// `fileURL(for:)` is where the snapshot of the note `id` names lives, at the root of the App Group container.
    private static func fileURL(for id: Int) -> URL {
        AppGroup.containerURL.appending(component: filePrefix + String(id) + fileSuffix, directoryHint: .notDirectory)
    }

    /// `save(note:fetchedAt:serverAddress:)` records the configured note's latest summary under its identifier.
    static func save(note: NoteTransferObject, fetchedAt: Date, serverAddress: URL) {
        do {
            try JSONEncoder().encode(Snapshot(note: note, fetchedAt: fetchedAt, serverAddress: serverAddress)).write(to: fileURL(for: note.id), options: .atomic)
            logger.debug("Saved the selected note's summary")
        } catch {
            logger.error("Could not save the selected note: \(error.localizedDescription)")
        }
    }

    /// `load(id:)` is the last saved summary of the note `id` names, or `nil` when there is none or it cannot be decoded.
    static func load(id: Int) -> Snapshot? {
        guard let data = try? Data(contentsOf: fileURL(for: id)) else {
            return nil
        }

        guard let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else {
            logger.notice("The saved selected note could not be decoded and is being ignored")
            return nil
        }

        return snapshot
    }

    /// `remove(id:)` forgets one configured note's saved summary, when the server no longer answers for it.
    static func remove(id: Int) {
        try? FileManager.default.removeItem(at: fileURL(for: id))
    }

    /// `clear()` forgets every saved summary, on sign-out and whenever the Keychain says nobody is signed in.
    static func clear() {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: AppGroup.containerURL.path)) ?? []

        for file in files where file.hasPrefix(filePrefix) {
            try? FileManager.default.removeItem(at: AppGroup.containerURL.appending(component: file, directoryHint: .notDirectory))
        }
    }
}
