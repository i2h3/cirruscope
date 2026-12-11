// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI
import WidgetKit

/// `ConversationMessagesWidget` shows the latest messages of the one Nextcloud Talk conversation its instance is configured with, newest first.
///
/// Tapping the card opens that conversation in the app behind the widget.
struct ConversationMessagesWidget: Widget {
    /// `kind` is the identifier WidgetKit tells this widget's configured instances apart by.
    ///
    /// It must stay stable for as long as the widget exists — instances already placed on a Home Screen are keyed by it, and changing it would orphan them.
    static let kind = "ConversationMessagesWidget"

    /// `body` declares the widget, the conversation each instance shows, and the sizes it offers.
    ///
    /// The three system families are the ones the design draws, the same as the other widgets'. The conversation is chosen in the configuration the system presents when the widget is added, and a tap on the card is a link opening that conversation.
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: SelectConversationIntent.self, provider: ConversationMessagesTimelineProvider()) { entry in
            ConversationMessagesWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("Conversation", comment: "The widget's name, used in the gallery somebody picks widgets from. It shows one conversation rather than a list of them, hence the singular, and the heading is drawn in capitals, which the app applies itself, so translate this in sentence case."))
        .description(Text("The latest messages of one of your Nextcloud Talk conversations.", comment: "The widget's description in the gallery somebody picks widgets from."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Previews

// These render in Xcode's canvas only with an iOS Simulator destination selected, for the reason the activity
// widget's previews comment gives. Each timeline carries a one-row list as well as a full one, because a card divides
// its height into a fixed number of slots whether or not there are rows for all of them.

#Preview("Small", as: .systemSmall) {
    ConversationMessagesWidget()
} timeline: {
    ConversationMessagesEntry(date: .now, content: .empty, conversationToken: "des1gn00", conversationName: "Design", fetchedAt: .now)
    ConversationMessagesEntry(date: .now, content: .feed(ConversationMessageRow.previewRows), conversationToken: "des1gn00", conversationName: "Design", fetchedAt: .now)
    ConversationMessagesEntry(date: .now, content: .feed(ConversationMessageRow.previewRows), conversationToken: "des1gn00", conversationName: "Design", fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    ConversationMessagesEntry(date: .now, content: .feed(Array(ConversationMessageRow.previewRows.prefix(1))), conversationToken: "des1gn00", conversationName: "Design", fetchedAt: .now)
    ConversationMessagesEntry(date: .now, content: .redacted)
    ConversationMessagesEntry(date: .now, content: .notSignedIn)
    ConversationMessagesEntry(date: .now, content: .unavailable)
    ConversationMessagesEntry(date: .now, content: .noConversation, conversationToken: "des1gn00", conversationName: "Design")
}

#Preview("Medium", as: .systemMedium) {
    ConversationMessagesWidget()
} timeline: {
    ConversationMessagesEntry(date: .now, content: .empty, conversationToken: "des1gn00", conversationName: "Design", fetchedAt: .now)
    ConversationMessagesEntry(date: .now, content: .feed(ConversationMessageRow.previewRows), conversationToken: "des1gn00", conversationName: "Design", fetchedAt: .now)
    ConversationMessagesEntry(date: .now, content: .feed(ConversationMessageRow.previewRows), conversationToken: "des1gn00", conversationName: "Design", fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    ConversationMessagesEntry(date: .now, content: .feed(Array(ConversationMessageRow.previewRows.prefix(1))), conversationToken: "des1gn00", conversationName: "Design", fetchedAt: .now)
    ConversationMessagesEntry(date: .now, content: .redacted)
    ConversationMessagesEntry(date: .now, content: .notSignedIn)
    ConversationMessagesEntry(date: .now, content: .unavailable)
    ConversationMessagesEntry(date: .now, content: .noConversation, conversationToken: "des1gn00", conversationName: "Design")
}

#Preview("Large", as: .systemLarge) {
    ConversationMessagesWidget()
} timeline: {
    ConversationMessagesEntry(date: .now, content: .empty, conversationToken: "des1gn00", conversationName: "Design", fetchedAt: .now)
    ConversationMessagesEntry(date: .now, content: .feed(ConversationMessageRow.previewRows), conversationToken: "des1gn00", conversationName: "Design", fetchedAt: .now)
    ConversationMessagesEntry(date: .now, content: .feed(ConversationMessageRow.previewRows), conversationToken: "des1gn00", conversationName: "Design", fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    ConversationMessagesEntry(date: .now, content: .feed(Array(ConversationMessageRow.previewRows.prefix(1))), conversationToken: "des1gn00", conversationName: "Design", fetchedAt: .now)
    ConversationMessagesEntry(date: .now, content: .redacted)
    ConversationMessagesEntry(date: .now, content: .notSignedIn)
    ConversationMessagesEntry(date: .now, content: .unavailable)
    ConversationMessagesEntry(date: .now, content: .noConversation, conversationToken: "des1gn00", conversationName: "Design")
}

extension ConversationMessageRow {
    /// `previewRows` is the sample feed the previews draw, newest first as the server answers, one row per slot the largest card holds.
    static var previewRows: [ConversationMessageRow] {
        [
            ConversationMessageRow(id: "110", actor: "Anja Kranz", text: "The new icons are in the shared folder", timestamp: .now.addingTimeInterval(-240)),
            ConversationMessageRow(id: "109", actor: "Marcel Durand", text: "Alice Adams check the release notes before the release", timestamp: .now.addingTimeInterval(-720)),
            ConversationMessageRow(id: "108", actor: "Lena Hoff", text: "Budget review moved to Thursday, 10:00 in the big room", timestamp: .now.addingTimeInterval(-2460)),
            ConversationMessageRow(id: "107", actor: "", text: "Lena Hoff created the conversation", timestamp: .now.addingTimeInterval(-3600), isSystemMessage: true),
            ConversationMessageRow(id: "106", actor: "Anja Kranz", text: nil, timestamp: .now.addingTimeInterval(-5400), isDeleted: true),
            ConversationMessageRow(id: "105", actor: "Tomás Rivas", text: "contract-final.pdf", timestamp: .now.addingTimeInterval(-7200)),
            ConversationMessageRow(id: "104", actor: "Marcel Durand", text: "See you there", timestamp: .now.addingTimeInterval(-9000)),
            ConversationMessageRow(id: "103", actor: "Lena Hoff", text: "Thanks, that answers my question about the API limits", timestamp: .now.addingTimeInterval(-86400)),
            ConversationMessageRow(id: "102", actor: "Anja Kranz", text: "Photos from the trip are uploaded now", timestamp: .now.addingTimeInterval(-90000)),
            ConversationMessageRow(id: "101", actor: "Marcel Durand", text: "Sounds good", timestamp: .now.addingTimeInterval(-172_800)),
        ]
    }
}
