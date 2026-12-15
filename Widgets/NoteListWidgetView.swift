// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI
import WidgetKit

/// `NoteListWidgetView` is the whole notes-list widget: a header, and whatever the entry says belongs under it.
struct NoteListWidgetView: View {
    /// `entry` is what to draw.
    let entry: NoteListEntry

    /// `family` is the size being drawn, which decides how many rows fit.
    @Environment(\.widgetFamily)
    private var family

    /// `body` draws the card.
    var body: some View {
        let style = ActivityStyle()

        return VStack(alignment: .leading, spacing: 2) {
            ActivityHeaderView(
                title: Text("Notes", comment: "The widget's name, used both in the gallery somebody picks widgets from and as the heading above the notes it lists. The heading is drawn in capitals, which the app applies itself, so translate this in sentence case."),
                style: style,
                isProminent: entry.content != .empty,
                size: headerSize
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
            case let .feed(notes):
                VStack(spacing: 0) {
                    ForEach(0 ..< rowCount, id: \.self) { index in
                        if index < notes.count {
                            NoteRowView(note: notes[index], compact: family == .systemSmall, style: style, serverAddress: entry.serverAddress)
                                .frame(maxHeight: .infinity)
                        } else {
                            Color.clear
                        }
                    }
                }
                .opacity(entry.isStale ? 0.45 : 1)

            case .empty:
                ActivityMessageView(
                    headline: "No notes yet",
                    message: "Notes you write in Nextcloud Notes will show up here.",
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
                    headline: "Notes unavailable",
                    message: "This server does not have its Notes app switched on.",
                    style: style
                )

            case .redacted:
                ActivityRedactedView(rowCount: rowCount, showsSubtitle: true, style: style)
        }
    }

    /// `footnote(_:)` is the stale line at the foot of the card, worded as in the other widgets.
    private func footnote(_ style: ActivityStyle) -> Text? {
        guard let fetchedAt = entry.fetchedAt, entry.isStale else {
            return nil
        }

        if family == .systemSmall {
            return Text("Can't reach server", comment: "Footnote on the small widget when the server could not be reached, so what is shown is older than it should be. The longer form, which also says when it was last read, does not fit the small card.")
                .font(.system(size: 8.5))
                .foregroundStyle(style.warning) as Text
        }

        return Text("Can't reach server · shown \(fetchedAt, format: .relative(presentation: .numeric, unitsStyle: .narrow))", comment: "Footnote on the widget when the server could not be reached, so the list shown is older than it should be. The placeholder is how long ago it was read.")
            .font(.system(size: 8.5))
            .foregroundStyle(style.warning) as Text
    }

    /// `rowCount` is how many rows this size holds.
    private var rowCount: Int {
        family == .systemLarge ? 8 : 3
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
