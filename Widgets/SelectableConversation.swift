// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import AppIntents
import Foundation

/// `SelectableConversation` is the conversation a conversation-messages widget instance is configured with, as the App Intents value the widget's parameter holds.
///
/// It lives in the widget extension rather than beside `ConversationEntity`, because the extension compiles `Core/` and `Widgets/` only, and it is deliberately thinner than that one: the widget's configuration picker needs a name and a token, not Spotlight metadata, so this carries no icon and donates nothing.
struct SelectableConversation: AppEntity, Hashable {
    /// `defaultQuery` is the query the system uses to enumerate, resolve, and suggest these values in the widget's configuration picker.
    static let defaultQuery = SelectableConversationQuery()

    /// `typeDisplayRepresentation` is the human-readable name of this value type, shown where the configuration picker names the kind of value.
    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Nextcloud Talk Conversation")
    }

    /// `token` is the conversation's Talk token, which is what the widget fetches the messages of and what the route opening the conversation requires.
    let token: String

    /// `name` is the conversation's display name, the one line the picker and the widget's heading draw.
    let name: String

    /// `id` is the conversation's token, stable for the life of the conversation, which is what a saved widget configuration keeps meaning the same conversation.
    var id: String {
        token
    }

    /// `displayRepresentation` is how a single conversation appears in the configuration picker.
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "Conversation in Nextcloud Talk")
    }

    /// `init(token:name:)` builds a selectable conversation from its parts.
    init(token: String, name: String) {
        self.token = token
        self.name = name
    }

    /// `init(_:)` bridges a conversation row of the saved feed into a selectable value.
    init(_ row: ConversationRow) {
        self.init(token: row.id, name: row.name)
    }
}
