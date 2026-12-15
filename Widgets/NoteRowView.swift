// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI

/// `NoteRowView` is one line of the notes-list widget: the note's title with its category beneath it, and how long ago it changed.
struct NoteRowView: View {
    /// `note` is the note being drawn.
    let note: NoteTransferObject

    /// `compact` is whether the row is drawn on the small card, where the modification time shares the category line at the trailing edge instead of trailing the whole row.
    let compact: Bool

    /// `style` is the resolved appearance to draw in.
    let style: ActivityStyle

    /// `serverAddress` is the server the row came from, which its tap address is built against, or `nil` when that is not known.
    let serverAddress: URL?

    /// `body` draws the row as a link to the note in the app, or as plain content when no tap address can be built.
    var body: some View {
        if let serverAddress, let url = NoteWebRoute.url(forID: note.id, on: serverAddress)?.url {
            Link(destination: url) {
                content
            }
        } else {
            content
        }
    }

    /// `content` is the row itself: the title on its own line, then the category and the modification time sharing the next line on the small card, or the time trailing the whole row on the larger ones.
    private var content: some View {
        Group {
            if compact {
                VStack(alignment: .leading, spacing: 0) {
                    titleText

                    HStack(spacing: 7) {
                        if note.category.isEmpty == false {
                            categoryText
                        }

                        Spacer(minLength: 0)
                        modificationText
                    }
                }
            } else {
                HStack(spacing: 7) {
                    VStack(alignment: .leading, spacing: 0) {
                        titleText

                        if note.category.isEmpty == false {
                            categoryText
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    modificationText
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// `titleText` is the note's title, which takes the full width of the row on its own line.
    private var titleText: some View {
        Text(verbatim: note.title)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(style.primaryText)
            .lineLimit(1)
            .truncationMode(.middle)
    }

    /// `categoryText` is the note's category, truncated at the trailing end when it would collide with the modification time.
    private var categoryText: some View {
        Text(verbatim: note.category)
            .font(.system(size: 9))
            .foregroundStyle(style.secondaryText)
            .lineLimit(1)
            .truncationMode(.tail)
    }

    /// `modificationText` is how long ago the note changed, kept whole so the category truncates first.
    private var modificationText: some View {
        Text(note.modification, format: .relative(presentation: .numeric, unitsStyle: .narrow))
            .font(.system(size: 9.5, weight: .medium))
            .foregroundStyle(style.tertiaryText)
            .lineLimit(1)
            .fixedSize()
            .layoutPriority(1)
    }
}
