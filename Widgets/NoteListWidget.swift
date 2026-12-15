// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI
import WidgetKit

/// `NoteListWidget` lists the notes of one Nextcloud Notes category, most recently changed first.
struct NoteListWidget: Widget {
    /// `kind` is the identifier WidgetKit tells this widget's configured instances apart by.
    ///
    /// It must stay stable for as long as the widget exists — instances already placed on a Home Screen are keyed by it, and changing it would orphan them.
    static let kind = "NoteListWidget"

    /// `body` declares the widget, the category each instance lists, and the sizes it offers.
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: NoteListIntent.self, provider: NoteListTimelineProvider()) { entry in
            NoteListWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("Notes", comment: "The widget's name, used both in the gallery somebody picks widgets from and as the heading above the notes it lists. The heading is drawn in capitals, which the app applies itself, so translate this in sentence case."))
        .description(Text("Your Nextcloud Notes, most recently changed first.", comment: "The widget's description in the gallery somebody picks widgets from."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Previews

// These render in Xcode's canvas only with an iOS Simulator destination selected, for the reason the activity
// widget's previews comment gives. Each timeline carries a one-row list as well as a full one, because a card divides
// its height into a fixed number of slots whether or not there are rows for all of them.

#Preview("Small", as: .systemSmall) {
    NoteListWidget()
} timeline: {
    NoteListEntry(date: .now, content: .empty, category: "Work", fetchedAt: .now)
    NoteListEntry(date: .now, content: .feed(NoteTransferObject.previewRows), category: "Work", fetchedAt: .now)
    NoteListEntry(date: .now, content: .feed(NoteTransferObject.previewRows), category: "Work", fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    NoteListEntry(date: .now, content: .feed(Array(NoteTransferObject.previewRows.prefix(1))), category: "Work", fetchedAt: .now)
    NoteListEntry(date: .now, content: .feed(Array(NoteTransferObject.previewRows.prefix(1))), category: "Work", fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    NoteListEntry(date: .now, content: .redacted)
    NoteListEntry(date: .now, content: .notSignedIn, category: "Work")
    NoteListEntry(date: .now, content: .unavailable, category: "Work")
}

#Preview("Medium", as: .systemMedium) {
    NoteListWidget()
} timeline: {
    NoteListEntry(date: .now, content: .empty, category: "Work", fetchedAt: .now)
    NoteListEntry(date: .now, content: .feed(NoteTransferObject.previewRows), category: "Work", fetchedAt: .now)
    NoteListEntry(date: .now, content: .feed(NoteTransferObject.previewRows), category: "Work", fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    NoteListEntry(date: .now, content: .feed(Array(NoteTransferObject.previewRows.prefix(1))), category: "Work", fetchedAt: .now)
    NoteListEntry(date: .now, content: .feed(Array(NoteTransferObject.previewRows.prefix(1))), category: "Work", fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    NoteListEntry(date: .now, content: .redacted)
    NoteListEntry(date: .now, content: .notSignedIn, category: "Work")
    NoteListEntry(date: .now, content: .unavailable, category: "Work")
}

#Preview("Large", as: .systemLarge) {
    NoteListWidget()
} timeline: {
    NoteListEntry(date: .now, content: .empty, category: "Work", fetchedAt: .now)
    NoteListEntry(date: .now, content: .feed(NoteTransferObject.previewRows), category: "Work", fetchedAt: .now)
    NoteListEntry(date: .now, content: .feed(NoteTransferObject.previewRows), category: "Work", fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    NoteListEntry(date: .now, content: .feed(Array(NoteTransferObject.previewRows.prefix(1))), category: "Work", fetchedAt: .now)
    NoteListEntry(date: .now, content: .feed(Array(NoteTransferObject.previewRows.prefix(1))), category: "Work", fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    NoteListEntry(date: .now, content: .redacted)
    NoteListEntry(date: .now, content: .notSignedIn, category: "Work")
    NoteListEntry(date: .now, content: .unavailable, category: "Work")
}

extension NoteTransferObject {
    /// `previewRows` is the sample list the previews draw, most recently changed first, one row per slot the largest card holds.
    static var previewRows: [NoteTransferObject] {
        [
            NoteTransferObject(id: 8, title: "Release checklist", category: "Work", isFavorite: true, isReadOnly: false, modification: .now.addingTimeInterval(-240)),
            NoteTransferObject(id: 7, title: "Ideas for the offsite", category: "Personal", isFavorite: false, isReadOnly: false, modification: .now.addingTimeInterval(-720)),
            NoteTransferObject(id: 6, title: "Reading list", category: "", isFavorite: false, isReadOnly: false, modification: .now.addingTimeInterval(-2460)),
            NoteTransferObject(id: 5, title: "Budget review notes", category: "Work", isFavorite: false, isReadOnly: false, modification: .now.addingTimeInterval(-3600)),
            NoteTransferObject(id: 4, title: "Trip itinerary", category: "Personal", isFavorite: false, isReadOnly: false, modification: .now.addingTimeInterval(-7200)),
            NoteTransferObject(id: 3, title: "Books to read", category: "", isFavorite: false, isReadOnly: false, modification: .now.addingTimeInterval(-86400)),
            NoteTransferObject(id: 2, title: "Gift ideas", category: "Personal", isFavorite: false, isReadOnly: false, modification: .now.addingTimeInterval(-90000)),
            NoteTransferObject(id: 1, title: "Old todo", category: "Work", isFavorite: false, isReadOnly: true, modification: .now.addingTimeInterval(-172_800)),
        ]
    }
}
