// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI
import WidgetKit
#if os(macOS)
    import AppKit
#else
    import UIKit
#endif

/// `ConversationMessagesWidgetView` is the whole widget: a header naming the configured conversation, and whatever the entry says belongs under it.
///
/// It mirrors `ConversationsWidgetView` — how a family maps onto the design's cards, how many rows fit, which scale they are drawn at — and differs in what it shows and where a tap goes: the rows are messages rather than conversations, and the card as a whole opens the configured conversation in the app, not Talk in general.
struct ConversationMessagesWidgetView: View {
    /// `entry` is what to draw.
    let entry: ConversationMessagesEntry

    /// `family` is the size being drawn, which decides the layout.
    @Environment(\.widgetFamily)
    private var family

    /// `body` draws the card, and makes it a link wherever it has something to open: the configured conversation where it shows messages, the app behind the widget where it does not.
    var body: some View {
        if let url = tapURL {
            Link(destination: url) {
                card
            }
        } else {
            card
        }
    }

    /// `tapURL` is where a tap on the card as a whole opens, or `nil` for the redacted shape, which is drawn before anything is fetched and must not claim to open anything.
    private var tapURL: URL? {
        switch entry.content {
            case .feed, .empty:
                guard let token = entry.conversationToken else {
                    return nil
                }

                return ConversationWebRoute.deepLink(forToken: token)
            case .notSignedIn, .unavailable, .chooseConversation, .noConversation:
                // None of these names a conversation to open, so the tap goes to the app behind the widget rather than to a conversation that is not there.
                return ConversationWebRoute.talkDeepLink
            case .redacted:
                return nil
        }
    }

    /// `card` draws the header and the content beneath it.
    private var card: some View {
        let style = ActivityStyle()

        return VStack(alignment: .leading, spacing: 2) {
            ActivityHeaderView(
                title: headerTitle,
                style: style,
                isProminent: entry.content != .empty,
                size: headerSize
            )

            // The content is hard-bounded to the height the header and the footnote leave, rather than merely
            // flexible: a flexible frame still lays out by ideal size once the list is taller than the space
            // left, which is what pushed the header out of the card. Bounded and bottom-aligned, a short
            // list sits at the bottom edge with the free space above it, so the latest message is always the
            // one in view, and a long one is cropped at the top.
            GeometryReader { geometry in
                content(style)
                    .frame(width: geometry.size.width, height: geometry.size.height, alignment: .bottomLeading)
                    .clipped()
                    // A list longer than the card is cropped at the top, so it fades out over one text line instead of stopping at a hard edge under the header. The fade is a mask on the rows, not an overlay in the card's colour, so it reads against whatever surface sits behind the widget: the card colour in light and dark mode, the system material in translucent mode.
                    .mask {
                        VStack(spacing: 0) {
                            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                                .frame(height: fadeHeight)
                            Color.black
                        }
                    }
            }

            if let footnote = footnote(style) {
                // Bounded because the list pays for every line of it, as in the conversations widget.
                footnote
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(style.cardBackground, for: .widget)
    }

    /// `headerTitle` is the configured conversation's name, which is what this widget is about, or the widget's own name where none is configured.
    private var headerTitle: Text {
        if let name = entry.conversationName {
            return Text(verbatim: name) as Text
        }

        return Text("Conversation", comment: "The widget's name, used in the gallery somebody picks widgets from and as the heading above the messages it lists when no conversation is configured. The heading is drawn in capitals, which the app applies itself, so translate this in sentence case.")
    }

    /// `content(_:)` is whatever the entry says belongs under the header.
    @ViewBuilder
    private func content(_ style: ActivityStyle) -> some View {
        switch entry.content {
            case let .feed(rows):
                // Reversed, because the rows arrive newest first and the latest message belongs at the bottom,
                // as in the conversation itself. The spacer pushes a short list down to the bottom edge, so the
                // latest message is always in view and the free space stays above the list; a long one is
                // cropped at the top. The spacing is the same between every pair, which is what makes the
                // list read as one.
                VStack(alignment: .leading, spacing: rowSpacing) {
                    ForEach(rows.reversed()) { row in
                        ConversationMessageRowView(row: row, layout: rowLayout, showsTime: showsTime, style: style)
                    }

                    Spacer(minLength: 0)
                }
                // The design dims a stale list rather than replacing it, so the rows stay exactly where they were and
                // only their weight changes.
                .opacity(entry.isStale ? 0.45 : 1)

            case .empty:
                ActivityMessageView(
                    headline: "No messages yet",
                    message: "Messages sent in this conversation will show up here.",
                    style: style
                )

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

            case .chooseConversation:
                ActivityMessageView(
                    headline: "No conversation chosen",
                    message: "Pick one by editing this widget.",
                    callToAction: "Open Cirruscope",
                    style: style
                )

            case .noConversation:
                ActivityMessageView(
                    headline: "Conversation unavailable",
                    message: "It may have been deleted, or you no longer take part in it.",
                    style: style
                )

            case .redacted:
                ConversationMessagesRedactedView(rowCount: rowCount, style: style)
        }
    }

    /// `rowSpacing` is the vertical padding between two messages, the same at every size so the list keeps one rhythm.
    private let rowSpacing: CGFloat = 8

    /// `fadeHeight` is how tall the alpha fade at the top of an overflowing list is: two lines of the rows' own font, so the fade tracks the text it fades.
    private var fadeHeight: CGFloat {
        let fontSize = ConversationMessageRowView.fontSize(for: rowLayout)

        #if os(macOS)
            return 2 * NSLayoutManager().defaultLineHeight(for: NSFont.systemFont(ofSize: fontSize))
        #else
            return 2 * UIFont.systemFont(ofSize: fontSize).lineHeight
        #endif
    }

    /// `footnote(_:)` is the dim line at the foot of the card, which only a stale list has: it says when its rows were last true, because rows with no date on them would simply read as current.
    private func footnote(_ style: ActivityStyle) -> Text? {
        guard let fetchedAt = entry.fetchedAt else {
            return nil
        }

        guard entry.isStale else {
            return nil
        }

        // The small card carries only the one fact that fits: that the server could not be reached. When the rows
        // were last read is dropped there, being too wide to sit under the heading.
        if family == .systemSmall {
            return Text("Can't reach server", comment: "Footnote on the small widget when the server could not be reached, so what is shown is older than it should be. The longer form, which also says when it was last read, does not fit the small card.")
                .font(.system(size: 8.5))
                .foregroundStyle(style.warning) as Text
        }

        return Text("Can't reach server · shown \(fetchedAt, format: .relative(presentation: .numeric, unitsStyle: .narrow))", comment: "Footnote on the widget when the server could not be reached, so the list shown is older than it should be. The placeholder is how long ago it was read.")
            .font(.system(size: 8.5))
            .foregroundStyle(style.warning) as Text
    }

    /// `rowCount` is how many rows the widget holds, the same at every size: the list is bottom-aligned and cropped at the top, so a small card simply shows the latest few of the same ten.
    private let rowCount = 10

    /// `rowLayout` is the scale the rows are drawn at, the same at every size as well.
    private let rowLayout: ActivityRowView.Layout = .regular

    /// `showsTime` is whether a row trails when the message was sent. The small card is about half a line wide, and the time there would be taken out of the message, so it stays hidden there; every larger card has the room.
    private var showsTime: Bool {
        family != .systemSmall
    }

    /// `headerSize` is the scale the header is drawn at, which the design grows with the card.
    private var headerSize: CGFloat {
        #if os(macOS)
            15
        #else
            family == .systemLarge ? 18 : 16
        #endif
    }
}
