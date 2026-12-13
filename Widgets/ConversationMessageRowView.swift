// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI

/// `ConversationMessageRowView` is one line of the conversation-messages widget: who sent the message and what it says, joined on one wrapping line, and how long ago.
///
/// Actor and text share one `Text` so the line wraps as a single paragraph, which is what makes the card's width do double duty; the actor part keeps the bold weight and primary colour, the text the secondary colour, both at the same size. A system message draws in the tertiary colour and italic, as does a deleted message's placeholder.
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
            messageText
                .frame(maxWidth: .infinity, alignment: .leading)

            if showsTime {
                Text(row.timestamp, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(style.tertiaryText)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        // Fixed vertically, so the row keeps its ideal height of up to two lines: a Text with a line limit is
        // flexible, and in the short message area of a small or medium card the stack would otherwise compress
        // every row to a single line rather than crop the list at the top.
        .fixedSize(horizontal: false, vertical: true)
        // One row is one thing to hear, in the order it is drawn: who sent the message, what it says, when it was sent.
        .accessibilityElement(children: .combine)
    }

    /// `messageText` is what the message says, in the one style its kind calls for.
    private var messageText: some View {
        Group {
            if row.isDeleted {
                Text("Message deleted", comment: "A message the server has deleted since it was sent, drawn in the widget in place of the text, which is no longer shown.")
                    .italic()
                    .foregroundStyle(style.tertiaryText)
            } else if row.isSystemMessage, let text = row.text {
                Text(verbatim: text)
                    .italic()
                    .foregroundStyle(style.tertiaryText)
            } else if let text = row.text, row.actor.isEmpty == false {
                // One Text for both parts, so the composite wraps as one paragraph: the actor keeps its
                // weight and colour, the message its colour, and both draw at the same size.
                let actor = Text(verbatim: "\(row.actor) ").fontWeight(.semibold).foregroundStyle(style.primaryText)
                let message = Text(verbatim: text).foregroundStyle(style.secondaryText)

                Text("\(actor)\(message)")
            } else if let text = row.text {
                Text(verbatim: text)
                    .foregroundStyle(style.secondaryText)
            } else {
                Color.clear
            }
        }
        .font(.system(size: fontSize))
        .lineLimit(2)
        .truncationMode(.tail)
    }

    /// `fontSize` is the size actor and text share, at this scale.
    private var fontSize: CGFloat {
        Self.fontSize(for: layout)
    }

    /// `fontSize(for:)` is the size actor and text share at a scale, which other views drawing at the same scale size themselves from, so a line of text is measured once.
    static func fontSize(for layout: ActivityRowView.Layout) -> CGFloat {
        layout == .compact ? 10.5 : 11.5
    }
}
