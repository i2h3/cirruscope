// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import AppIntents
import Foundation
import os
import Rainmaker
import WidgetKit

/// `NoteTimelineProvider` decides what one note widget instance shows and when WidgetKit should ask again.
struct NoteTimelineProvider: AppIntentTimelineProvider {
    /// `Intent` is the configuration this provider serves.
    typealias Intent = SelectNoteIntent

    /// `Entry` is what this provider produces.
    typealias Entry = NoteEntry

    /// `refreshInterval` is how long WidgetKit is asked to wait before rebuilding the timeline.
    private static let refreshInterval: TimeInterval = 30 * 60

    /// `logger` records what the provider decides about a fetch under the `NoteTimelineProvider` category.
    private static let logger = Logger(for: NoteTimelineProvider.self)

    /// `recommendationLimit` is how many notes are offered as widget configurations, most recently changed first.
    private static let recommendationLimit = 5

    /// `bodyLimit` is how much of a fetched note's text is carried into the entry: enough for the largest card, but bounded, so a note holding a pasted log of several MB can neither exhaust the extension's memory nor sit whole in the archived entry.
    private static let bodyLimit = 2000

    /// `placeholder(in:)` is the redacted shape WidgetKit draws before anything has been fetched.
    func placeholder(in _: Context) -> NoteEntry {
        NoteEntry(date: .now, content: .redacted)
    }

    /// `snapshot(for:in:)` is what the widget gallery shows: the saved metadata of the configured note, never a network wait.
    func snapshot(for intent: SelectNoteIntent, in context: Context) async -> NoteEntry {
        guard context.isPreview == false else {
            return NoteEntry(date: .now, content: .redacted)
        }

        guard let id = intent.note?.note.id else {
            return NoteEntry(date: .now, content: .redacted)
        }

        guard let snapshot = SelectedNoteStore.load(id: id) else {
            return NoteEntry(date: .now, content: .redacted)
        }

        return NoteEntry(date: .now, content: .note(body: nil), noteID: id, noteTitle: snapshot.note.title, fetchedAt: snapshot.fetchedAt, serverAddress: snapshot.serverAddress)
    }

    /// `timeline(for:in:)` fetches the configured note in full and hands WidgetKit one entry plus when to come back.
    func timeline(for intent: SelectNoteIntent, in _: Context) async -> Timeline<NoteEntry> {
        let entry = await Self.entry(for: intent.note)

        return Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(Self.refreshInterval)))
    }

    /// `recommendations()` offers the most recently changed notes as configurations, so adding the widget with one pre-chosen is one tap.
    func recommendations() -> [AppIntentRecommendation<SelectNoteIntent>] {
        guard let notes = NoteFeedStore.load()?.notes else {
            return []
        }

        return Array(notes.sortedByModification().prefix(Self.recommendationLimit)).map { note in
            AppIntentRecommendation(intent: SelectNoteIntent(note: SelectableNote(note)), description: note.title)
        }
    }

    /// `entry(for:)` turns one fetch into the entry that fetch means.
    private static func entry(for selection: SelectableNote?) async -> NoteEntry {
        guard let selection else {
            return NoteEntry(date: .now, content: .chooseNote)
        }

        guard let id = Int(selection.id) else {
            return NoteEntry(date: .now, content: .chooseNote)
        }

        switch await SingleNote.fetch(id: id, reason: "widget") {
            case let .fetched(note, account):
                let fetchedAt = Date.now
                let summary = NoteTransferObject(id: note.id, title: note.title, category: note.category, isFavorite: note.isFavorite, isReadOnly: note.isReadOnly, modification: note.modification)

                // The metadata is saved even when the body is not readable, so a later stale draw still names the note; the body itself is never saved.
                SelectedNoteStore.save(note: summary, fetchedAt: fetchedAt, serverAddress: account.server)

                if let accounts = try? Keychain.storedAccounts(), accounts.contains(account) == false {
                    logger.notice("The account this note belongs to signed out while it was being fetched; forgetting it")
                    SelectedNoteStore.clear()
                    return NoteEntry(date: .now, content: .notSignedIn)
                }

                guard note.hasError == false else {
                    return NoteEntry(date: .now, content: .noteUnavailable, noteID: id, noteTitle: note.title, fetchedAt: fetchedAt, serverAddress: account.server)
                }

                // The heading the card already shows and the cap both happen here, so the entry carries only the text the card can draw and the view draws the body as it is.
                let body = String(NotePlainText.removingDuplicateHeading(of: note.title, from: note.content).prefix(Self.bodyLimit))

                return NoteEntry(date: .now, content: .note(body: body), noteID: id, noteTitle: note.title, fetchedAt: fetchedAt, serverAddress: account.server)

            case .noAccount:
                SelectedNoteStore.clear()
                return NoteEntry(date: .now, content: .notSignedIn)

            case .unavailable:
                SelectedNoteStore.remove(id: id)
                return NoteEntry(date: .now, content: .unavailable, noteID: id, noteTitle: selection.note.title)

            case .notFound:
                SelectedNoteStore.remove(id: id)
                return NoteEntry(date: .now, content: .noteUnavailable, noteID: id, noteTitle: selection.note.title)

            case .credentialsRejected:
                SelectedNoteStore.clear()
                return NoteEntry(date: .now, content: .notSignedIn)

            case .cancelled, .unreachable:
                guard let snapshot = SelectedNoteStore.load(id: id) else {
                    return NoteEntry(date: .now, content: .redacted, noteID: id, noteTitle: selection.note.title)
                }

                return NoteEntry(date: .now, content: .note(body: nil), noteID: id, noteTitle: snapshot.note.title, fetchedAt: snapshot.fetchedAt, isStale: true, serverAddress: snapshot.serverAddress)
        }
    }
}
