// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI

/// `ConversationRowView` is one line of the conversations widget: the conversation's picture badged with its unread state, the conversation's name with its last message beneath it, and how long ago it was last active.
///
/// Like the activity row, the text stacks in two lines — which conversation, and what was last said in it — and the whole row is a link opening that conversation in the app.
struct ConversationRowView: View {
    /// `row` is the conversation being drawn.
    let row: ConversationRow

    /// `layout` is the scale to draw at.
    let layout: ActivityRowView.Layout

    /// `showsTime` trails how long ago the conversation was last active, which every card but the small one has the width for.
    let showsTime: Bool

    /// `style` is the resolved appearance to draw in.
    let style: ActivityStyle

    /// `serverAddress` is the server the row came from, which its avatar's picture was cached under, or `nil` when that is not known.
    let serverAddress: URL?

    /// `accountName` is the login name the row was fetched as, the other half of the key its avatar's picture was cached under, or `nil` when that is not known.
    let accountName: String?

    /// `body` draws the row as a link to the conversation in the app, or as plain content when the row's token cannot form a tap address.
    var body: some View {
        if let url = ConversationWebRoute.deepLink(forToken: row.id) {
            Link(destination: url) {
                content
            }
        } else {
            content
        }
    }

    /// `content` is the row itself.
    private var content: some View {
        HStack(spacing: layout == .compact ? 7 : 9) {
            ConversationAvatarView(row: row, diameter: avatarDiameter, style: style, serverAddress: serverAddress, accountName: accountName)

            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: row.name)
                    .font(.system(size: layout == .compact ? 10.5 : 11.5, weight: .semibold))
                    .foregroundStyle(style.primaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if let lastMessage = row.lastMessage {
                    Text(verbatim: lastMessage)
                        .font(.system(size: layout == .compact ? 9 : 9.5))
                        .foregroundStyle(style.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if showsTime {
                Text(row.lastActivity, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(style.tertiaryText)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        // One row is one thing to hear, in the order it is drawn: which conversation, what was last said in it, how much is unread in it, when it was last active.
        .accessibilityElement(children: .combine)
    }

    /// `avatarDiameter` is the circle size the design gives this scale.
    private var avatarDiameter: CGFloat {
        switch layout {
            case .compact: 21
            case .regular: 23
        }
    }
}
