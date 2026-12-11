// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI

/// `ConversationMessageRowView` is one line of the conversation-messages widget: who sent the message and what it says, joined on one wrapping line, and how long ago.
///
/// Actor and text share one `Text` so the line wraps as a single paragraph, which is what makes the card's width do double duty; the actor part keeps the bold weight and primary colour, the text the secondary colour, both at the same size. A system message has no actor, and draws as the text alone. A deleted message draws a placeholder instead of the text the server no longer stands behind.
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
                if row.isDeleted {
                    Text("Message deleted", comment: "A message the server has deleted since it was sent, drawn in the widget in place of the text, which is no longer shown.")
                        .font(.system(size: fontSize))
                        .italic()
                        .foregroundStyle(style.secondaryText)
                        .lineLimit(2)
                        .truncationMode(.tail)
                } else if let text = row.text, row.actor.isEmpty == false {
                    // One Text for both parts, so the composite wraps as one paragraph: the actor keeps its
                    // weight and colour, the message its colour, and both draw at the same size.
                    (Text(verbatim: "\(row.actor) ").fontWeight(.semibold).foregroundStyle(style.primaryText) + Text(verbatim: text).foregroundStyle(style.secondaryText))
                        .font(.system(size: fontSize))
                        .lineLimit(2)
                        .truncationMode(.tail)
                } else if let text = row.text {
                    Text(verbatim: text)
                        .font(.system(size: fontSize))
                        .foregroundStyle(style.secondaryText)
                        .lineLimit(2)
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

    /// `fontSize` is the size actor and text share, at this scale.
    private var fontSize: CGFloat {
        layout == .compact ? 10.5 : 11.5
    }
}
