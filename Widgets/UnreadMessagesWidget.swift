// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI
import WidgetKit

/// `UnreadMessagesWidget` shows how many Nextcloud Talk messages of the connected account are unread, and in how many of them the account was mentioned.
struct UnreadMessagesWidget: Widget {
    /// `kind` is the identifier WidgetKit tells this widget's instances apart by.
    ///
    /// It must stay stable for as long as the widget exists — instances already placed on a Home Screen are keyed by it, and changing it would orphan them.
    static let kind = "UnreadMessagesWidget"

    /// `body` declares the widget and the one size it offers.
    ///
    /// The small card is the only family: the widget is two numbers, and a larger card would have nothing to fill it with. Taps are a link in the view, opening Talk in the app behind the widget.
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: UnreadMessagesTimelineProvider()) { entry in
            UnreadMessagesWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("Cirruscope", comment: "The unread-messages widget's name in the gallery somebody picks widgets from. Cirruscope is the application's own name and is not translated."))
        .description(Text("Your unread Nextcloud Talk messages and mentions.", comment: "The unread-messages widget's description in the gallery somebody picks widgets from."))
        .supportedFamilies([.systemSmall])
    }
}

// MARK: - Previews

// These render in Xcode's canvas only with an iOS Simulator destination selected, for the reason the activity
// widget's previews comment gives.

#Preview("Small", as: .systemSmall) {
    UnreadMessagesWidget()
} timeline: {
    UnreadMessagesEntry(date: .now, content: .counts(unread: 0, mentions: 0), fetchedAt: .now)
    UnreadMessagesEntry(date: .now, content: .counts(unread: 5, mentions: 0), fetchedAt: .now)
    UnreadMessagesEntry(date: .now, content: .counts(unread: 12, mentions: 2), fetchedAt: .now)
    UnreadMessagesEntry(date: .now, content: .counts(unread: 12, mentions: 2), fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    UnreadMessagesEntry(date: .now, content: .redacted)
    UnreadMessagesEntry(date: .now, content: .notSignedIn)
    UnreadMessagesEntry(date: .now, content: .unavailable)
}
