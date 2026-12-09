// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation

/// `ConversationLastMessage` is the last message of a conversation as the room list reports it, reduced to what a preview line can show.
///
/// The server sends the message text with `{placeholder}` markers where a rich parameter — a mentioned user, a shared file — belongs, and `messageParameters` maps each marker to its value. `preview` resolves those markers to their names, which is all a one-line subtitle can carry.
struct ConversationLastMessage: Decodable, Sendable {
    /// `Parameter` is one rich parameter a `{placeholder}` in `message` stands for.
    struct Parameter: Decodable, Sendable {
        /// `name` is the parameter's display name, e.g. the mentioned user's or the shared file's name.
        let name: String?
    }

    /// `message` is the message text with `{placeholder}` markers for its rich parameters.
    let message: String

    /// `messageParameters` maps each `{placeholder}` in `message` to its value.
    let messageParameters: [String: Parameter]?

    /// `preview` is the message as one line of plain text, with placeholders resolved to their parameter names, or `nil` when there is no message to show.
    var preview: String? {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)

        guard trimmed.isEmpty == false else {
            return nil
        }

        var text = trimmed

        for (placeholder, parameter) in messageParameters ?? [:] {
            if let name = parameter.name {
                text = text.replacingOccurrences(of: "{\(placeholder)}", with: name)
            }
        }

        return text
    }
}
