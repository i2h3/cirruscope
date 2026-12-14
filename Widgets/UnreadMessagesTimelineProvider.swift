// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import os
import WidgetKit

/// `UnreadMessagesTimelineProvider` decides what the unread-messages widget shows and when WidgetKit should ask again.
struct UnreadMessagesTimelineProvider: TimelineProvider {
    /// `refreshInterval` is how long WidgetKit is asked to wait before rebuilding the timeline.
    ///
    /// Half an hour is a ceiling rather than a promise: the system spends a widget's refreshes as it sees fit and routinely gives fewer. While an account stays signed in this interval is the only thing that refreshes the widget on its own schedule; the apps ask for an immediate reload when they sign in or out and when a Talk notification arrives, so the widget neither keeps drawing an account that has gone nor waits out an unread message that has arrived.
    private static let refreshInterval: TimeInterval = 30 * 60

    /// `logger` records what the provider decides about a fetch under the `UnreadMessagesTimelineProvider` category.
    private static let logger = Logger(for: UnreadMessagesTimelineProvider.self)

    /// `rowLimit` is how many rows the saved feed keeps, the same list the conversations widget draws.
    private static let rowLimit = 8

    /// `placeholder(in:)` is the redacted shape WidgetKit draws before anything has been fetched, and whenever it wants the widget's outline without its content.
    func placeholder(in _: Context) -> UnreadMessagesEntry {
        UnreadMessagesEntry(date: .now, content: .redacted)
    }

    /// `getSnapshot(in:completion:)` is what the widget gallery shows.
    ///
    /// A gallery preview must not wait on a network request or show somebody's real counts while they are browsing widgets to add, so it answers immediately: the saved feed's totals when there are any, and the redacted bars when there are not.
    func getSnapshot(in context: Context, completion: @escaping @Sendable (UnreadMessagesEntry) -> Void) {
        guard context.isPreview == false, let snapshot = ConversationFeedStore.load() else {
            completion(UnreadMessagesEntry(date: .now, content: .redacted))
            return
        }

        completion(UnreadMessagesEntry(date: .now, content: Self.content(for: snapshot.rows), fetchedAt: snapshot.fetchedAt))
    }

    /// `getTimeline(in:completion:)` fetches the conversations and hands WidgetKit one entry with their unread totals plus when to come back.
    func getTimeline(in _: Context, completion: @escaping @Sendable (Timeline<UnreadMessagesEntry>) -> Void) {
        Task {
            let entry = await Self.entry()

            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(Self.refreshInterval))))
        }
    }

    /// `content(for:)` reduces a conversation list to the totals the widget draws.
    ///
    /// The totals come from the whole list, not the rows the feed keeps: an unread message in a conversation outside the eight most recent still counts.
    private static func content(for rows: [ConversationRow]) -> UnreadMessagesEntry.Content {
        .counts(unread: rows.reduce(0) { $0 + $1.unreadCount }, mentions: rows.filter(\.hasUnreadMention).count)
    }

    /// `entry()` turns one fetch into the entry that fetch means.
    ///
    /// The same rule as the conversations widget's: an unreachable server and a cancelled refresh have learned nothing about the totals, so whatever was last known stays on screen, dimmed and dated, while a definite answer — no account, no Talk app — says so plainly.
    private static func entry() async -> UnreadMessagesEntry {
        switch await RecentConversations.fetch(reason: "widget") {
            case let .fetched(rows, account):
                let fetchedAt = Date.now

                ConversationFeedStore.save(rows: Array(rows.prefix(rowLimit)), fetchedAt: fetchedAt, serverAddress: account.server, accountName: account.credentials.user)

                // The account may have signed out while this was fetching, in the app's process rather than this one.
                // Checked after saving rather than before, so the two processes cannot interleave between the check
                // and the write: the app clears the credentials before the saved feed, so either this sees them gone
                // and takes the rows back itself, or it saved them before the app's own clear, which removes them.
                if let accounts = try? Keychain.storedAccounts(), accounts.contains(account) == false {
                    logger.notice("The account these totals belong to signed out while they were being fetched; forgetting them")
                    ConversationFeedStore.clear()
                    return UnreadMessagesEntry(date: .now, content: .notSignedIn)
                }

                return UnreadMessagesEntry(date: .now, content: content(for: rows), fetchedAt: fetchedAt)

            case .noAccount:
                ConversationFeedStore.clear()
                return UnreadMessagesEntry(date: .now, content: .notSignedIn)

            case .endpointUnavailable:
                return UnreadMessagesEntry(date: .now, content: .unavailable)

            case .credentialsRejected:
                ConversationFeedStore.clear()
                return UnreadMessagesEntry(date: .now, content: .notSignedIn)

            case .cancelled, .unreachable:
                guard let snapshot = ConversationFeedStore.load() else {
                    return UnreadMessagesEntry(date: .now, content: .redacted)
                }

                return UnreadMessagesEntry(date: .now, content: content(for: snapshot.rows), fetchedAt: snapshot.fetchedAt, isStale: true)
        }
    }
}
