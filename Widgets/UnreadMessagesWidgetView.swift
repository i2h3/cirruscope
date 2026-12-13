// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI
import WidgetKit

/// `UnreadMessagesWidgetView` is the whole widget: the app's name as heading, and the account's unread totals under it, each number on its own line in large type with its label beneath.
///
/// The mention total is drawn in the accent colour, because being mentioned is the more urgent of the two. The card as a whole opens Talk in the app behind the widget wherever it has counts to show.
struct UnreadMessagesWidgetView: View {
    /// `entry` is what to draw.
    let entry: UnreadMessagesEntry

    /// `body` draws the card, and makes it a link to Talk wherever it has something to open.
    var body: some View {
        if let url = ConversationWebRoute.talkDeepLink, isTappable {
            Link(destination: url) {
                card
            }
        } else {
            card
        }
    }

    /// `isTappable` is whether the card as a whole opens Talk when tapped: the redacted shape is drawn before anything is fetched and must not claim to open anything.
    private var isTappable: Bool {
        switch entry.content {
            case .counts, .notSignedIn, .unavailable:
                true
            case .redacted:
                false
        }
    }

    /// `card` draws the header, the content, and the footnote a stale entry earns.
    private var card: some View {
        let style = ActivityStyle()

        return VStack(alignment: .leading, spacing: 2) {
            ActivityHeaderView(
                title: Text("Cirruscope", comment: "The heading above the unread totals, which is the application's own name and is not translated."),
                style: style,
                isProminent: true,
                size: 15
            )

            content(style)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            if let footnote = footnote(style) {
                footnote
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(style.cardBackground, for: .widget)
    }

    /// `content(_:)` is whatever the entry says belongs under the header.
    @ViewBuilder
    private func content(_ style: ActivityStyle) -> some View {
        switch entry.content {
            case let .counts(unread, mentions):
                VStack(alignment: .leading, spacing: 10) {
                    if unread == 0 {
                        Text("No unread messages", comment: "The unread-messages widget when the account has no unread Talk message at all.")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(style.primaryText)
                    } else {
                        countBlock(unread, label: unread == 1 ? "unread message" : "unread messages", labelColor: style.secondaryText, numberColor: style.primaryText)

                        if mentions > 0 {
                            countBlock(mentions, label: mentions == 1 ? "mention" : "mentions", labelColor: style.accent, numberColor: style.accent)
                        }
                    }
                }
                // The design dims stale totals rather than replacing them, so the numbers stay where they were and only their weight changes.
                .opacity(entry.isStale ? 0.45 : 1)

            case .notSignedIn:
                ActivityMessageView(
                    headline: "Not signed in",
                    message: "Open Cirruscope to add your Nextcloud server.",
                    callToAction: "Open Cirruscope",
                    style: style
                )

            case .unavailable:
                ActivityMessageView(
                    headline: "Talk unavailable",
                    message: "This server does not have its Talk app switched on.",
                    style: style
                )

            case .redacted:
                ConversationMessagesRedactedView(rowCount: 2, style: style)
        }
    }

    /// `countBlock(_:label:labelColor:numberColor:)` draws one total: the number on its own line in large type, the label underneath in standard size.
    private func countBlock(_ count: Int, label: LocalizedStringKey, labelColor: some ShapeStyle, numberColor: some ShapeStyle) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(count)")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(numberColor)
                .lineLimit(1)

            Text(label, comment: "Label under the large unread or mention count in the unread-messages widget. The singular keys are used when the count is one.")
                .font(.system(size: 11))
                .foregroundStyle(labelColor)
        }
    }

    /// `footnote(_:)` is the dim line at the foot of the card, which only a stale entry has: it says when its totals were last true, because numbers with no date on them would simply read as current.
    private func footnote(_ style: ActivityStyle) -> Text? {
        guard let fetchedAt = entry.fetchedAt else {
            return nil
        }

        guard entry.isStale else {
            return nil
        }

        // The small card carries only the one fact that fits: that the server could not be reached. When the totals
        // were last read is dropped there, being too wide to sit under the heading.
        return Text("Can't reach server", comment: "Footnote on the small widget when the server could not be reached, so what is shown is older than it should be. The longer form, which also says when it was last read, does not fit the small card.")
            .font(.system(size: 8.5))
            .foregroundStyle(style.warning) as Text
    }
}
