// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import AppIntents
import Foundation
import os

/// `SelectableConversationQuery` supplies `SelectableConversation` values to the widget's configuration picker: it enumerates the Talk conversations of the connected account, resolves tokens back to values, and matches them by name.
///
/// The conversations come from the saved feed when it has any, and from a fetch when it does not, because the picker runs in the widget extension, where the app's own store is not compiled, and a picker over an empty list is a picker the user cannot use. The feed is the list the conversations widget last drew, which is the same list most recently active first.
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
    func entities(for identifiers: [SelectableConversation.ID]) async throws -> [SelectableConversation] {
        let conversations = await Self.all()

        return identifiers.compactMap { identifier in
            conversations.first { $0.id == identifier }
        }
    }

    /// `entities(matching:)` is every conversation whose name contains `string`, case-insensitively.
    func entities(matching string: String) async throws -> [SelectableConversation] {
        await Self.all().filter { $0.name.localizedCaseInsensitiveContains(string) }
    }

    /// `all()` is the conversations to pick from: the saved feed's rows when it has any, otherwise a fresh fetch.
    private static func all() async -> [SelectableConversation] {
        if let rows = ConversationFeedStore.load()?.rows, rows.isEmpty == false {
            return rows.map(SelectableConversation.init)
        }

        guard case let .fetched(rows, _) = await RecentConversations.fetch(reason: "widget configuration") else {
            return []
        }

        return rows.map(SelectableConversation.init)
    }
}
