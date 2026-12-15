// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import AppIntents
import Foundation
import os

/// `SelectableNoteQuery` supplies `SelectableNote` values to the widget's configuration picker: it enumerates the connected account's notes, resolves identifiers back to values, and matches them by title or category.
///
/// The picker runs in the widget extension, where the app's own store is not compiled, so the listing methods fetch fresh and fall back to the saved feed, while resolving a configured note answers from the saved feed first.
struct SelectableNoteQuery: EntityQuery, EntityStringQuery, EnumerableEntityQuery {
    /// `logger` records query activity under the `SelectableNoteQuery` category.
    private static let logger = Logger(for: SelectableNoteQuery.self)

    /// `suggestionLimit` is how many notes are offered without the user having typed anything.
    private static let suggestionLimit = 10

    /// `allEntities()` is every note the saved feed or the server lists.
    func allEntities() async throws -> [SelectableNote] {
        let notes = await Self.all()
        Self.logger.notice("allEntities: returning \(notes.count, privacy: .public) note(s)")
        return notes.map(SelectableNote.init)
    }

    /// `suggestedEntities()` is what the picker offers without the user typing anything: the most recently changed notes.
    func suggestedEntities() async throws -> [SelectableNote] {
        try await Array(allEntities().prefix(Self.suggestionLimit))
    }

    /// `entities(for:)` resolves each requested identifier back to a value, silently dropping notes the account no longer has.
    func entities(for identifiers: [SelectableNote.ID]) async throws -> [SelectableNote] {
        var notes = NoteFeedStore.load()?.notes ?? []

        if identifiers.contains(where: { identifier in notes.contains { String($0.id) == identifier } == false }) {
            notes += await Self.all()
        }

        return identifiers.compactMap { identifier in notes.first { String($0.id) == identifier }.map(SelectableNote.init) }
    }

    /// `entities(matching:)` is every note whose title or category contains `string`, case-insensitively.
    func entities(matching string: String) async throws -> [SelectableNote] {
        await Self.all().filter { $0.title.localizedCaseInsensitiveContains(string) || $0.category.localizedCaseInsensitiveContains(string) }.map(SelectableNote.init)
    }

    /// `all()` is the notes to pick from: a fresh fetch of the summaries, falling back to the saved feed when the server cannot be reached.
    private static func all() async -> [NoteTransferObject] {
        switch await RecentNotes.fetch(reason: "widget configuration") {
            case let .fetched(notes, _):
                notes.sortedByModification()
            case .noAccount, .endpointUnavailable, .credentialsRejected, .cancelled, .unreachable:
                NoteFeedStore.load()?.notes.sortedByModification() ?? []
        }
    }
}
