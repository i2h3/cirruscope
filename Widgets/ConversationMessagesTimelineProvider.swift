// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import AppIntents
import Foundation
import os
import WidgetKit

/// `ConversationMessagesTimelineProvider` decides what one conversation-messages widget instance shows and when WidgetKit should ask again.
struct ConversationMessagesTimelineProvider: AppIntentTimelineProvider {
    /// `Intent` is the configuration this provider serves.
    typealias Intent = SelectConversationIntent

    /// `Entry` is what this provider produces.
    typealias Entry = ConversationMessagesEntry

    /// `refreshInterval` is how long WidgetKit is asked to wait before rebuilding the timeline.
    ///
    /// Half an hour is a ceiling rather than a promise: the system spends a widget's refreshes as it sees fit and routinely gives fewer. While an account stays signed in this interval is the only thing that refreshes the widget on its own schedule; the apps ask for an immediate reload when they sign in or out and when a Talk notification arrives, so the widget neither keeps drawing an account that has gone nor waits out a message that has arrived.
    private static let refreshInterval: TimeInterval = 30 * 60

    /// `logger` records what the provider decides about a fetch under the `ConversationMessagesTimelineProvider` category.
    private static let logger = Logger(for: ConversationMessagesTimelineProvider.self)

    /// `rowLimit` is how many rows the largest layout draws, and so how many are kept.
    private static let rowLimit = 10

    /// `recommendationLimit` is how many conversations are offered as widget configurations, most recently active first.
    private static let recommendationLimit = 5

    /// `placeholder(in:)` is the redacted shape WidgetKit draws before anything has been fetched, and whenever it wants the widget's outline without its content.
    func placeholder(in _: Context) -> ConversationMessagesEntry {
        ConversationMessagesEntry(date: .now, content: .redacted)
    }

    /// `snapshot(for:in:)` is what the widget gallery shows.
    ///
    /// A gallery preview must not wait on a network request or show somebody's real messages while they are browsing widgets to add, so it answers immediately: the saved messages of the configured conversation when there are any, and the redacted bars when there are not.
    func snapshot(for intent: SelectConversationIntent, in context: Context) async -> ConversationMessagesEntry {
        guard context.isPreview == false, let snapshot = intent.conversation.flatMap({ ConversationMessagesStore.load(token: $0.id) }) else {
            return ConversationMessagesEntry(date: .now, content: .redacted)
        }

        return ConversationMessagesEntry(date: .now, content: Self.content(for: snapshot.rows), conversationToken: intent.conversation?.id, conversationName: intent.conversation?.name, fetchedAt: snapshot.fetchedAt)
    }

    /// `timeline(for:in:)` fetches the latest messages of the configured conversation and hands WidgetKit one entry plus when to come back.
    func timeline(for intent: SelectConversationIntent, in _: Context) async -> Timeline<ConversationMessagesEntry> {
        let entry = await Self.entry(for: intent.conversation)

        return Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(Self.refreshInterval)))
    }

    /// `recommendations()` offers the most recently active conversations as configurations, so adding the widget with one pre-chosen is one tap.
    func recommendations() -> [AppIntentRecommendation<SelectConversationIntent>] {
        guard let rows = ConversationFeedStore.load()?.rows else {
            return []
        }

        return Array(rows.prefix(Self.recommendationLimit)).map { row in
            AppIntentRecommendation(intent: SelectConversationIntent(conversation: SelectableConversation(row)), description: row.name)
        }
    }

    /// `content(for:)` is what a set of rows means, which is not a feed at all when there are none.
    private static func content(for rows: [ConversationMessageRow]) -> ConversationMessagesEntry.Content {
        rows.isEmpty ? .empty : .feed(rows)
    }

    /// `entry(for:)` turns one fetch into the entry that fetch means.
    ///
    /// The two failures that carry over are the transient ones. An unreachable server and a cancelled refresh have learned nothing about what the conversation contains, so whatever was last known stays on screen, dimmed and dated. Everything else has learned something definite — there is no account, or the configured conversation no longer answers — and says so plainly, because a stale list under one of those would be a lie about why it is old.
    private static func entry(for conversation: SelectableConversation?) async -> ConversationMessagesEntry {
        guard let conversation, conversation.id.isEmpty == false else {
            return ConversationMessagesEntry(date: .now, content: .chooseConversation)
        }

        let token = conversation.id

        switch await LatestMessages.fetch(token: token, reason: "widget") {
            case let .fetched(rows, account):
                let visible = Array(rows.prefix(rowLimit))
                let fetchedAt = Date.now

                ConversationMessagesStore.save(ConversationMessagesStore.Snapshot(token: token, rows: visible, fetchedAt: fetchedAt, serverAddress: account.server, accountName: account.credentials.user))

                // The account may have signed out while this was fetching, in the app's process rather than this one.
                // Checked after saving rather than before, so the two processes cannot interleave between the check
                // and the write: the app clears the credentials before the saved messages, so either this sees them
                // gone and takes the rows back itself, or it saved them before the app's own clear, which removes
                // them. A Keychain that cannot be read says nothing about that, and leaves the rows in place.
                if let accounts = try? Keychain.storedAccounts(), accounts.contains(account) == false {
                    logger.notice("The account these messages belong to signed out while they were being fetched; forgetting them")
                    ConversationMessagesStore.clear()
                    return ConversationMessagesEntry(date: .now, content: .notSignedIn)
                }

                return ConversationMessagesEntry(
                    date: .now,
                    content: content(for: visible),
                    conversationToken: token,
                    conversationName: conversation.name,
                    fetchedAt: fetchedAt
                )

            case .noAccount:
                // A signed-out account's rows must not come back as the stale state of the next one. The app clears
                // the saved messages when it signs out, and the widget clears them too whenever the Keychain says
                // nobody is signed in, which covers anything a timeline fetched for that account managed to save
                // after all.
                ConversationMessagesStore.clear()
                return ConversationMessagesEntry(date: .now, content: .notSignedIn)

            case .conversationUnavailable:
                ConversationMessagesStore.remove(token: token)
                return ConversationMessagesEntry(date: .now, content: .noConversation, conversationToken: token, conversationName: conversation.name)

            case .credentialsRejected:
                // The stored app password was revoked, so the account is no longer usable and the widget asks for the
                // same thing a fresh install does: open the app and connect. Its rows go for the reason they do above.
                ConversationMessagesStore.clear()
                return ConversationMessagesEntry(date: .now, content: .notSignedIn)

            case .cancelled, .unreachable:
                guard let snapshot = ConversationMessagesStore.load(token: token) else {
                    return ConversationMessagesEntry(date: .now, content: .redacted, conversationToken: token, conversationName: conversation.name)
                }

                return ConversationMessagesEntry(date: .now, content: content(for: snapshot.rows), conversationToken: token, conversationName: conversation.name, fetchedAt: snapshot.fetchedAt, isStale: true)
        }
    }
}
