// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import os
import WidgetKit

/// `ConversationsTimelineProvider` decides what the conversations widget shows and when WidgetKit should ask again.
struct ConversationsTimelineProvider: TimelineProvider {
    /// `refreshInterval` is how long WidgetKit is asked to wait before rebuilding the timeline.
    ///
    /// Half an hour is a ceiling rather than a promise: the system spends a widget's refreshes as it sees fit and routinely gives fewer. While an account stays signed in this interval is the only thing that refreshes the widget on its own schedule; the apps ask for an immediate reload when they sign in or out and when a Talk notification arrives, so the widget neither keeps drawing an account that has gone nor waits out an unread message that has arrived.
    private static let refreshInterval: TimeInterval = 30 * 60

    /// `logger` records what the provider decides about a fetch under the `ConversationsTimelineProvider` category.
    private static let logger = Logger(for: ConversationsTimelineProvider.self)

    /// `rowLimit` is how many rows the largest layout draws, and so how many are kept.
    private static let rowLimit = 8

    /// `placeholder(in:)` is the redacted shape WidgetKit draws before anything has been fetched, and whenever it wants the widget's outline without its content.
    func placeholder(in _: Context) -> ConversationsEntry {
        ConversationsEntry(date: .now, content: .redacted)
    }

    /// `getSnapshot(in:completion:)` is what the widget gallery shows.
    ///
    /// A gallery preview must not wait on a network request or show somebody's real conversations while they are browsing widgets to add, so it answers immediately: the saved feed when there is one, and the redacted bars when there is not.
    func getSnapshot(in context: Context, completion: @escaping @Sendable (ConversationsEntry) -> Void) {
        guard context.isPreview == false, let snapshot = ConversationFeedStore.load() else {
            completion(ConversationsEntry(date: .now, content: .redacted))
            return
        }

        completion(ConversationsEntry(date: .now, content: Self.content(for: snapshot.rows), fetchedAt: snapshot.fetchedAt, serverAddress: snapshot.serverAddress, accountName: snapshot.accountName))
    }

    /// `getTimeline(in:completion:)` fetches the most recently active conversations and hands WidgetKit one entry plus when to come back.
    func getTimeline(in _: Context, completion: @escaping @Sendable (Timeline<ConversationsEntry>) -> Void) {
        Task {
            let entry = await Self.entry()

            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(Self.refreshInterval))))
        }
    }

    /// `content(for:)` is what a set of rows means, which is not a feed at all when there are none.
    private static func content(for rows: [ConversationRow]) -> ConversationsEntry.Content {
        rows.isEmpty ? .empty : .feed(rows)
    }

    /// `entry()` turns one fetch into the entry that fetch means.
    ///
    /// The two failures that carry over are the transient ones. An unreachable server and a cancelled refresh have learned nothing about what the list contains, so whatever was last known stays on screen, dimmed and dated. Everything else has learned something definite — there is no account, or the instance has no Talk app — and says so plainly, because a stale list under one of those would be a lie about why it is old.
    private static func entry() async -> ConversationsEntry {
        switch await RecentConversations.fetch(reason: "widget") {
            case let .fetched(rows, account):
                let visible = Array(rows.prefix(rowLimit))
                let fetchedAt = Date.now

                await refreshAvatars(for: visible, of: account)
                ConversationFeedStore.save(rows: visible, fetchedAt: fetchedAt, serverAddress: account.server, accountName: account.credentials.user)

                // The account may have signed out while this was fetching, in the app's process rather than this one.
                // Checked after saving rather than before, so the two processes cannot interleave between the check
                // and the write: the app clears the credentials before the saved feed, so either this sees them gone
                // and takes the rows back itself, or it saved them before the app's own clear, which removes them.
                // A Keychain that cannot be read says nothing about that, and leaves the rows in place.
                if let accounts = try? Keychain.storedAccounts(), accounts.contains(account) == false {
                    logger.notice("The account these rows belong to signed out while they were being fetched; forgetting them")
                    ConversationFeedStore.clear()
                    return ConversationsEntry(date: .now, content: .notSignedIn)
                }

                return ConversationsEntry(
                    date: .now,
                    content: content(for: visible),
                    fetchedAt: fetchedAt,
                    serverAddress: account.server,
                    accountName: account.credentials.user
                )

            case .noAccount:
                // A signed-out account's rows must not come back as the stale state of the next one. The app clears
                // the saved feed when it signs out, and the widget clears it too whenever the Keychain says nobody is
                // signed in, which covers anything a timeline fetched for that account managed to save after all.
                ConversationFeedStore.clear()
                return ConversationsEntry(date: .now, content: .notSignedIn)

            case .endpointUnavailable:
                return ConversationsEntry(date: .now, content: .unavailable)

            case .credentialsRejected:
                // The stored app password was revoked, so the account is no longer usable and the widget asks for the
                // same thing a fresh install does: open the app and connect. Its rows go for the reason they do above.
                ConversationFeedStore.clear()
                return ConversationsEntry(date: .now, content: .notSignedIn)

            case .cancelled, .unreachable:
                guard let snapshot = ConversationFeedStore.load() else {
                    return ConversationsEntry(date: .now, content: .redacted)
                }

                return ConversationsEntry(date: .now, content: content(for: snapshot.rows), fetchedAt: snapshot.fetchedAt, isStale: true, serverAddress: snapshot.serverAddress, accountName: snapshot.accountName)
        }
    }

    /// `refreshAvatars(for:of:)` fetches the picture of every conversation the new rows name from `account`'s server, so the next draw has them.
    private static func refreshAvatars(for rows: [ConversationRow], of account: ServerAccount) async {
        guard rows.isEmpty == false else {
            return
        }

        let identified = rows.map { (token: $0.id, avatarVersion: $0.avatarVersion) }

        // The account the rows were fetched as, rather than the Keychain asked again: the pictures belong to the
        // server the rows came from, and every further read is one more trip through the Keychain for an answer the
        // fetch already had.
        await ConversationAvatars.shared.refresh(conversations: identified, accountName: account.credentials.user, on: ServerConnection.authenticated(account, session: ServerConnection.widgetSession))
    }
}
