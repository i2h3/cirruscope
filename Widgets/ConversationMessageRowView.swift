// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI

/// `ConversationMessageRowView` is one line of the conversation-messages widget: who sent the message with what it says beneath the name, and how long ago.
///
/// A system message has no actor, and draws as the text alone. A deleted message draws a placeholder line instead of the text the server no longer stands behind.
struct ConversationMessageRowView: View {
    /// `row` is the message being drawn.
    let row: ConversationMessageRow

    /// `layout` is the scale to draw at.
    let layout: ActivityRowView.Layout

    /// `showsTime` trails how long ago the message was sent, which every card but the small one has the width for.
    let showsTime: Bool

    /// `style` is the resolved appearance to draw in.
    let style: ActivityStyle

    /// `body` draws the row.
    var body: some View {
        HStack(spacing: layout == .compact ? 7 : 9) {
            VStack(alignment: .leading, spacing: 0) {
                if row.actor.isEmpty == false {
                    Text(verbatim: row.actor)
                        .font(.system(size: layout == .compact ? 10.5 : 11.5, weight: .semibold))
                        .foregroundStyle(style.primaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                if row.isDeleted {
                    Text("Message deleted", comment: "A message the server has deleted since it was sent, drawn in the widget in place of the text, which is no longer shown.")
                        .font(.system(size: layout == .compact ? 9 : 9.5))
                        .italic()
                        .foregroundStyle(style.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else if let text = row.text {
                    Text(verbatim: text)
                        .font(.system(size: layout == .compact ? 9 : 9.5))
                        .foregroundStyle(style.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if showsTime {
                Text(row.timestamp, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(style.tertiaryText)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        // One row is one thing to hear, in the order it is drawn: who sent the message, what it says, when it was sent.
        .accessibilityElement(children: .combine)
    }
}
