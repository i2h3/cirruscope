// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI
import WidgetKit

/// `ConversationsWidgetView` is the whole widget: a header, and whatever the entry says belongs under it.
///
/// It mirrors `ActivityWidgetView` — how a family maps onto the design's cards, how many rows fit, which scale they are drawn at, which of them trail the time — and differs only in what a row is: a conversation's name with its last message beneath it, where the activity row names a file and its folder.
struct ConversationsWidgetView: View {
    /// `entry` is what to draw.
    let entry: ConversationsEntry

    /// `family` is the size being drawn, which decides the layout.
    @Environment(\.widgetFamily)
    private var family

    /// `body` draws the card, and makes it a link to Talk in the app wherever it shows no rows of its own to tap.
    var body: some View {
        if let url = ConversationWebRoute.talkDeepLink, isTappable {
            Link(destination: url) {
                card
            }
        } else {
            card
        }
    }

    /// `isTappable` is whether the card as a whole opens Talk when tapped: its feed's rows are links of their own, and the redacted shape is drawn before anything is fetched and must not claim to open anything.
    private var isTappable: Bool {
        switch entry.content {
            case .feed, .redacted:
                false
            case .empty, .notSignedIn, .unavailable:
                true
        }
    }

    /// `card` draws the header and the content beneath it.
    private var card: some View {
        let style = ActivityStyle()

        return VStack(alignment: .leading, spacing: 2) {
            ActivityHeaderView(
                title: Text("Conversations", comment: "The widget's name, used both in the gallery somebody picks widgets from and as the heading above the conversations it lists. The heading is drawn in capitals, which the app applies itself, so translate this in sentence case — and as a word rather than a transliteration."),
                style: style,
                isProminent: entry.content != .empty,
                size: headerSize
            )

            content(style)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            if let footnote = footnote(style) {
                // Bounded because the list pays for every line of it. The sentence wraps to two on a small card in
                // German, and a translation long enough to want a third would be taking it out of the rows.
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
            case let .feed(rows):
                VStack(spacing: 0) {
                    ForEach(0 ..< rowCount, id: \.self) { index in
                        feedRow(rows, at: index, style: style)
                            .frame(maxHeight: .infinity)
                    }
                }
                // The design dims a stale list rather than replacing it, so the rows stay exactly where they were and
                // only their weight changes. Whoever glances at it sees the same list, visibly no longer current.
                .opacity(entry.isStale ? 0.45 : 1)

            case .empty:
                ActivityMessageView(
                    headline: "No conversations yet",
                    message: "Talk conversations you join will show up here.",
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

            case .redacted:
                ActivityRedactedView(rowCount: rowCount, showsSubtitle: true, style: style)
        }
    }

    /// `feedRow(_:at:style:)` is the row belonging to one of the card's slots, or the empty space where a shorter list has none.
    ///
    /// A card draws the full number of slots its size holds whether or not there are rows for all of them, and the slots divide the list's height equally between them, exactly as the activity widget's feed does, so nothing moves when real rows replace the redacted bars.
    @ViewBuilder
    private func feedRow(_ rows: [ConversationRow], at index: Int, style: ActivityStyle) -> some View {
        if index < rows.count {
            ConversationRowView(row: rows[index], layout: rowLayout, showsTime: showsTime, style: style, serverAddress: entry.serverAddress, accountName: entry.accountName)
        } else {
            Color.clear
        }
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

    /// `rowCount` is how many rows this size holds, taken from the design's cards.
    ///
    /// The medium card holds what the small one does. It is wider, which buys the time a column of its own, but it is exactly as tall, and height is what a row costs.
    private var rowCount: Int {
        family == .systemLarge ? 10 : 3
    }

    /// `rowLayout` is the scale this size draws its rows at.
    ///
    /// Only the large card has the height to spare for the larger setting. The other two are the same card at different widths and are drawn the same way.
    private var rowLayout: ActivityRowView.Layout {
        family == .systemLarge ? .regular : .compact
    }

    /// `showsTime` is whether a row trails how long ago the conversation was last active, which is a matter of width rather than of height.
    ///
    /// The small card is about half a line wide, and the time there would be taken out of the name. Every larger card has the room.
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
