// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation

/// `ConversationListResponse` is the OCS envelope of `GET apps/spreed/api/v4/room` as this app reads it, including the last message of each conversation.
///
/// Rainmaker's `Conversation` deliberately does not model `lastMessage`, so the widget's list is fetched with `Server.makeOCSRequest` against the same endpoint and decoded into this type instead of through `Server.conversations()`.
struct ConversationListResponse: Decodable, Sendable {
    /// `OCS` is the envelope wrapping the status of the request and the list of conversations.
    struct OCS: Decodable, Sendable {
        /// `Meta` is the status of the OCS request.
        struct Meta: Decodable, Sendable {
            /// `status` is the textual status, which is `"ok"` for a successful request.
            let status: String

            /// `statuscode` is the numeric OCS status code.
            let statuscode: Int

            /// `message` is the optional message explaining a failure.
            let message: String?
        }

        /// `meta` is the status of the request.
        let meta: Meta

        /// `data` is the conversations the server lists.
        let data: [ConversationListEntry]
    }

    /// `ocs` is the envelope.
    let ocs: OCS
}
