// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI
import WidgetKit

/// `NoteWidgetView` is the whole single-note widget: a header naming the configured note, and the beginning of its text beneath it.
struct NoteWidgetView: View {
    /// `entry` is what to draw.
    let entry: NoteEntry

    /// `family` is the size being drawn, which decides how much text fits.
    @Environment(\.widgetFamily)
    private var family

    /// `body` draws the card, and makes it a link to the configured note wherever there is one to open.
    var body: some View {
        if let url = tapURL {
            Link(destination: url) {
                card
            }
        } else {
            card
        }
    }

    /// `tapURL` is where a tap on the card as a whole opens, or `nil` for the redacted shape.
    private var tapURL: URL? {
        guard case .note = entry.content else {
            return nil
        }

        guard let id = entry.noteID else {
            return nil
        }

        guard let serverAddress = entry.serverAddress else {
            return nil
        }

        return NoteWebRoute.url(forID: id, on: serverAddress)?.url
    }

    /// `card` draws the header and the content beneath it.
    private var card: some View {
        let style = ActivityStyle()

        return VStack(alignment: .leading, spacing: 2) {
            ActivityHeaderView(
                title: headerTitle,
                style: style,
                isProminent: entry.content != .redacted,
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

    /// `headerTitle` is the configured note's title, or the widget's own name where none is configured.
    private var headerTitle: Text {
        if let title = entry.noteTitle {
            return Text(verbatim: title) as Text
        }

        return Text("Note", comment: "The widget's name, used both in the gallery somebody picks widgets from and as the heading above the note it shows. The heading is drawn in capitals, which the app applies itself, so translate this in sentence case.")
    }

    /// `content(_:)` is whatever the entry says belongs under the header.
    @ViewBuilder
    private func content(_ style: ActivityStyle) -> some View {
        switch entry.content {
            case let .note(body):
                if let body {
                    // `verbatim` keeps the note's Markdown from being interpreted; the card is plain text for now, and the frame plus `lineLimit` decide how much of it fits. The provider already removed a first heading repeating the note's title and capped the text.
                    Text(verbatim: body)
                        .font(.system(size: family == .systemSmall ? 10 : 11))
                        .foregroundStyle(style.primaryText)
                        .lineLimit(family == .systemSmall ? 6 : nil)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .opacity(entry.isStale ? 0.45 : 1)
                } else {
                    ActivityMessageView(
                        headline: "Note stale",
                        message: "The latest text is not cached; it refreshes when the server is reachable.",
                        style: style
                    )
                }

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

            case .noteUnavailable:
                ActivityMessageView(
                    headline: "Note unavailable",
                    message: "It may have been deleted, or the server could not read it.",
                    style: style
                )

            case .chooseNote:
                ActivityMessageView(
                    headline: "No note chosen",
                    message: "Pick one by editing this widget.",
                    callToAction: "Open Cirruscope",
                    style: style
                )

            case .redacted:
                ActivityRedactedView(rowCount: 1, showsSubtitle: true, style: style)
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

    /// `headerSize` is the scale the header is drawn at, which the design grows with the card.
    private var headerSize: CGFloat {
        #if os(macOS)
            15
        #else
            family == .systemLarge ? 18 : 16
        #endif
    }
}
