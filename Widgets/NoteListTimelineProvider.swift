// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import AppIntents
import Foundation
import os
import WidgetKit

/// `NoteListTimelineProvider` decides what one notes-list widget instance shows and when WidgetKit should ask again.
struct NoteListTimelineProvider: AppIntentTimelineProvider {
    /// `Intent` is the configuration this provider serves.
    typealias Intent = NoteListIntent

    /// `Entry` is what this provider produces.
    typealias Entry = NoteListEntry

    /// `refreshInterval` is how long WidgetKit is asked to wait before rebuilding the timeline.
    private static let refreshInterval: TimeInterval = 30 * 60

    /// `logger` records what the provider decides about a fetch under the `NoteListTimelineProvider` category.
    private static let logger = Logger(for: NoteListTimelineProvider.self)

    /// `rowLimit` is how many rows the largest layout draws, and so how many are kept.
    private static let rowLimit = 8

    /// `placeholder(in:)` is the redacted shape WidgetKit draws before anything has been fetched.
    func placeholder(in _: Context) -> NoteListEntry {
        NoteListEntry(date: .now, content: .redacted)
    }

    /// `snapshot(for:in:)` is what the widget gallery shows: the saved list, filtered to the configured category, never a network wait.
    func snapshot(for intent: NoteListIntent, in context: Context) async -> NoteListEntry {
        guard context.isPreview == false else {
            return NoteListEntry(date: .now, content: .redacted)
        }

        guard let snapshot = NoteFeedStore.load() else {
            return NoteListEntry(date: .now, content: .redacted)
        }

        return Self.entry(for: snapshot.notes, category: intent.category, fetchedAt: snapshot.fetchedAt, isStale: false, serverAddress: snapshot.serverAddress)
    }

    /// `timeline(for:in:)` fetches the note summaries and hands WidgetKit one entry plus when to come back.
    func timeline(for intent: NoteListIntent, in _: Context) async -> Timeline<NoteListEntry> {
        let entry = await Self.entry(for: intent.category)

        return Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(Self.refreshInterval)))
    }

    /// `entry(for:)` fetches every summary and turns the configured category's share of them into an entry.
    private static func entry(for category: String?) async -> NoteListEntry {
        switch await RecentNotes.fetch(reason: "widget") {
            case let .fetched(notes, account):
                let fetchedAt = Date.now

                NoteFeedStore.save(notes: notes, fetchedAt: fetchedAt, serverAddress: account.server)

                if let accounts = try? Keychain.storedAccounts(), accounts.contains(account) == false {
                    logger.notice("The account these notes belong to signed out while they were being fetched; forgetting them")
                    NoteFeedStore.clear()
                    return NoteListEntry(date: .now, content: .notSignedIn, category: category)
                }

                return Self.entry(for: notes, category: category, fetchedAt: fetchedAt, isStale: false, serverAddress: account.server)

            case .noAccount:
                NoteFeedStore.clear()
                return NoteListEntry(date: .now, content: .notSignedIn, category: category)

            case .endpointUnavailable:
                return NoteListEntry(date: .now, content: .unavailable, category: category)

            case .credentialsRejected:
                NoteFeedStore.clear()
                return NoteListEntry(date: .now, content: .notSignedIn, category: category)

            case .cancelled, .unreachable:
                guard let snapshot = NoteFeedStore.load() else {
                    return NoteListEntry(date: .now, content: .redacted, category: category)
                }

                return Self.entry(for: snapshot.notes, category: category, fetchedAt: snapshot.fetchedAt, isStale: true, serverAddress: snapshot.serverAddress)
        }
    }

    /// `entry(for:category:fetchedAt:isStale:serverAddress:)` filters, sorts and bounds a fetched list into an entry.
    private static func entry(for notes: [NoteTransferObject], category: String?, fetchedAt: Date, isStale: Bool, serverAddress: URL) -> NoteListEntry {
        let visible = Array(notes.filtered(byCategory: category).sortedByModification().prefix(rowLimit))

        return NoteListEntry(date: .now, content: visible.isEmpty ? .empty : .feed(visible), category: category, fetchedAt: fetchedAt, isStale: isStale, serverAddress: serverAddress)
    }
}
