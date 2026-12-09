// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation

/// `WidgetTapRoute` reads the address a tap on the conversations widget handed the app as the request it stands for.
///
/// The widget sends addresses on the `cirruscope` scheme — `cirruscope://talk` for the card's body, `cirruscope://conversation/<token>` for a row — which the apps register in their property lists. Every address is resolved against the connected server and proven to stay on it by `SameOriginURL`, exactly as a tapped server notification's link is, so a stale widget row cannot send the app anywhere the server did not name.
enum WidgetTapRoute {
    /// `request(for:serverAddress:)` is the `EntityOpening.Request` `url` asks for while the connected server is `serverAddress`, or `nil` when `url` is not an address the widget sends or no server is connected.
    static func request(for url: URL, serverAddress: URL?) -> EntityOpening.Request? {
        guard url.scheme == ConversationWebRoute.deepLinkScheme else {
            return nil
        }

        guard let serverAddress else {
            return nil
        }

        switch url.host {
            case "talk":
                // Talk registers its root route `call` at the server's own root, which `ServerAppPath` maps to the app.
                return SameOriginURL(components: ["call"], relativeTo: serverAddress).map { .page($0) }

            case "conversation":
                guard url.pathComponents.count == 2, let token = url.pathComponents.last, token.isEmpty == false else {
                    return nil
                }

                return ConversationWebRoute.url(forToken: token, on: serverAddress).map { .page($0) }

            default:
                return nil
        }
    }
}
