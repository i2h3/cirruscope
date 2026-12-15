// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI
import WidgetKit

/// `NoteWidget` shows the beginning of the one Nextcloud Notes note its instance is configured with.
///
/// Tapping the card opens that note in the app behind the widget.
struct NoteWidget: Widget {
    /// `kind` is the identifier WidgetKit tells this widget's configured instances apart by.
    ///
    /// It must stay stable for as long as the widget exists — instances already placed on a Home Screen are keyed by it, and changing it would orphan them.
    static let kind = "NoteWidget"

    /// `body` declares the widget, the note each instance shows, and the sizes it offers.
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: SelectNoteIntent.self, provider: NoteTimelineProvider()) { entry in
            NoteWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("Note", comment: "The widget's name, used both in the gallery somebody picks widgets from and as the heading above the note it shows. The heading is drawn in capitals, which the app applies itself, so translate this in sentence case."))
        .description(Text("The beginning of one of your Nextcloud Notes.", comment: "The widget's description in the gallery somebody picks widgets from."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Previews

// These render in Xcode's canvas only with an iOS Simulator destination selected, for the reason the activity
// widget's previews comment gives. Each timeline carries a fresh note, a stale one whose text is not carried, and
// the states a configured instance can be in.

#Preview("Small", as: .systemSmall) {
    NoteWidget()
} timeline: {
    NoteEntry(date: .now, content: .note(body: "- [ ] App Store texts\n- [ ] TestFlight build\n- [ ] Website privacy copy"), noteID: 8, noteTitle: "Release checklist", fetchedAt: .now)
    NoteEntry(date: .now, content: .note(body: nil), noteID: 8, noteTitle: "Release checklist", fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    NoteEntry(date: .now, content: .chooseNote)
    NoteEntry(date: .now, content: .notSignedIn)
    NoteEntry(date: .now, content: .unavailable)
    NoteEntry(date: .now, content: .noteUnavailable, noteID: 8, noteTitle: "Release checklist")
    NoteEntry(date: .now, content: .redacted)
}

#Preview("Medium", as: .systemMedium) {
    NoteWidget()
} timeline: {
    NoteEntry(date: .now, content: .note(body: "- [ ] App Store texts\n- [ ] TestFlight build\n- [ ] Website privacy copy"), noteID: 8, noteTitle: "Release checklist", fetchedAt: .now)
    NoteEntry(date: .now, content: .note(body: nil), noteID: 8, noteTitle: "Release checklist", fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    NoteEntry(date: .now, content: .chooseNote)
    NoteEntry(date: .now, content: .notSignedIn)
    NoteEntry(date: .now, content: .unavailable)
    NoteEntry(date: .now, content: .noteUnavailable, noteID: 8, noteTitle: "Release checklist")
    NoteEntry(date: .now, content: .redacted)
}

#Preview("Large", as: .systemLarge) {
    NoteWidget()
} timeline: {
    NoteEntry(date: .now, content: .note(body: "- [ ] App Store texts\n- [ ] TestFlight build\n- [ ] Website privacy copy"), noteID: 8, noteTitle: "Release checklist", fetchedAt: .now)
    NoteEntry(date: .now, content: .note(body: nil), noteID: 8, noteTitle: "Release checklist", fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    NoteEntry(date: .now, content: .chooseNote)
    NoteEntry(date: .now, content: .notSignedIn)
    NoteEntry(date: .now, content: .unavailable)
    NoteEntry(date: .now, content: .noteUnavailable, noteID: 8, noteTitle: "Release checklist")
    NoteEntry(date: .now, content: .redacted)
}
