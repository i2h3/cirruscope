// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import AppIntents
import Foundation
import os

/// `SelectableConversationQuery` supplies `SelectableConversation` values to the widget's configuration picker: it enumerates the Talk conversations of the connected account, resolves tokens back to values, and matches them by name.
///
/// The picker's own methods — `allEntities()`, `suggestedEntities()`, `entities(matching:)` — fetch the server's full list fresh, falling back to the saved feed when the server cannot be reached, because the picker runs in the widget extension, where the app's own store is not compiled, and a picker over an empty list is a picker the user cannot use. Resolving a configured conversation (`entities(for:)`) does the opposite: the saved feed first, a fresh fetch only for a token it does not hold, so a timeline at login does not fetch the whole list once per widget instance. The list is most recently active first, the same order the conversations widget and Spotlight use.
struct SelectableConversationQuery: EntityQuery, EntityStringQuery, EnumerableEntityQuery {
    /// `logger` records query activity under the `SelectableConversationQuery` category.
    private static let logger = Logger(for: SelectableConversationQuery.self)

    /// `suggestionLimit` is how many conversations are offered without the user having typed anything, bounded because nothing bounds how many conversations an account takes part in.
    private static let suggestionLimit = 10

    /// `allEntities()` is every Talk conversation the saved feed or the server lists.
    func allEntities() async throws -> [SelectableConversation] {
        let conversations = await Self.all()
        Self.logger.notice("allEntities: returning \(conversations.count, privacy: .public) conversation(s)")
        return conversations
    }

    /// `suggestedEntities()` is what the picker offers without the user typing anything: the most recently active conversations.
    func suggestedEntities() async throws -> [SelectableConversation] {
        try await Array(allEntities().prefix(Self.suggestionLimit))
    }

    /// `entities(for:)` resolves each requested token back to a value, silently dropping the ones the account no longer takes part in.
    ///
    /// The system calls this on every timeline of every configured widget instance, so it answers from the saved feed first and fetches only when a requested token is not in it: the feed keeps just the rows the widget draws, and a configured conversation can be older than those. A fetch that fails still falls back to the feed, so a login without a network resolves what the last successful fetch saved.
    func entities(for identifiers: [SelectableConversation.ID]) async throws -> [SelectableConversation] {
        var conversations = ConversationFeedStore.load()?.rows.map(SelectableConversation.init) ?? []

        if identifiers.contains(where: { identifier in conversations.contains { $0.id == identifier } == false }) {
            conversations += await Self.all()
        }

        return identifiers.compactMap { identifier in conversations.first { $0.id == identifier } }
    }

    /// `entities(matching:)` is every conversation whose name contains `string`, case-insensitively.
    func entities(matching string: String) async throws -> [SelectableConversation] {
        await Self.all().filter { $0.name.localizedCaseInsensitiveContains(string) }
    }

    /// `all()` is the conversations to pick from: a fresh fetch of the full list, which is every conversation the account takes part in, falling back to the saved feed when the server cannot be reached.
    ///
    /// The saved feed alone is not enough: the conversations widget stores only the rows it draws, so a picker over it could never offer the rest, including conversations Spotlight already indexes.
    private static func all() async -> [SelectableConversation] {
        switch await RecentConversations.fetch(reason: "widget configuration") {
            case let .fetched(rows, _):
                rows.map(SelectableConversation.init)
            case .noAccount, .endpointUnavailable, .credentialsRejected, .cancelled, .unreachable:
                ConversationFeedStore.load()?.rows.map(SelectableConversation.init) ?? []
        }
    }
}
