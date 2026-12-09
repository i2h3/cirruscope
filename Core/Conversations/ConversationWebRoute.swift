// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation

/// `ConversationWebRoute` is where a Nextcloud Talk conversation lives in the web interface.
enum ConversationWebRoute {
    /// `appID` is the identifier of the Nextcloud app that owns a conversation, which is what its icon is cached under.
    static let appID = "spreed"

    /// `url(forToken:on:)` is the address of the conversation `token` names on `serverAddress`, or `nil` when there is no address to be confident in.
    static func url(forToken token: String, on serverAddress: URL) -> SameOriginURL? {
        SameOriginURL(components: ["call", token], relativeTo: serverAddress)
    }

    /// `deepLinkScheme` is the URL scheme both apps register, so a tap on the conversations widget can ask the app behind it to open Talk.
    static let deepLinkScheme = "cirruscope"

    /// `talkDeepLink` is the address a tap on the widget's body, outside any row, opens in the app: Talk itself.
    static var talkDeepLink: URL? {
        URL(string: "\(deepLinkScheme)://talk")
    }

    /// `deepLink(forToken:)` is the address a tap on the row of the conversation `token` names opens in the app, or `nil` when the token cannot form one.
    static func deepLink(forToken token: String) -> URL? {
        guard token.isEmpty == false, token.contains("/") == false else {
            return nil
        }

        return URL(string: "\(deepLinkScheme)://conversation/\(token)")
    }
}
