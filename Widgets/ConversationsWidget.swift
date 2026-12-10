// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI
import WidgetKit

/// `ConversationsWidget` lists the recently active Nextcloud Talk conversations of the connected account, most recent first, each badged with its unread count or a mention.
struct ConversationsWidget: Widget {
    /// `kind` is the identifier WidgetKit tells this widget's configured instances apart by.
    ///
    /// It must stay stable for as long as the widget exists — instances already placed on a Home Screen are keyed by it, and changing it would orphan them.
    static let kind = "ConversationsWidget"

    /// `body` declares the widget and the sizes it offers.
    ///
    /// The three system families are the ones the design draws, the same as the activity widget's. Taps are links in the view: each row opens its conversation, and the card's other states open Talk in the app behind the widget.
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: ConversationsTimelineProvider()) { entry in
            ConversationsWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("Conversations", comment: "The widget's name, used both in the gallery somebody picks widgets from and as the heading above the conversations it lists. The heading is drawn in capitals, which the app applies itself, so translate this in sentence case — and as a word rather than a transliteration."))
        .description(Text("Your recently active Nextcloud Talk conversations.", comment: "The widget's description in the gallery somebody picks widgets from."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Previews

// These render in Xcode's canvas only with an iOS Simulator destination selected, for the reason the activity
// widget's previews comment gives. Each timeline carries a one-row list as well as a full one, because a card divides
// its height into a fixed number of slots whether or not there are rows for all of them.

#Preview("Small", as: .systemSmall) {
    ConversationsWidget()
} timeline: {
    ConversationsEntry(date: .now, content: .empty, fetchedAt: .now)
    ConversationsEntry(date: .now, content: .feed(ConversationRow.previewRows), fetchedAt: .now)
    ConversationsEntry(date: .now, content: .feed(ConversationRow.previewRows), fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    ConversationsEntry(date: .now, content: .feed(Array(ConversationRow.previewRows.prefix(1))), fetchedAt: .now)
    ConversationsEntry(date: .now, content: .feed(Array(ConversationRow.previewRows.prefix(1))), fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    ConversationsEntry(date: .now, content: .redacted)
    ConversationsEntry(date: .now, content: .notSignedIn)
    ConversationsEntry(date: .now, content: .unavailable)
}

#Preview("Medium", as: .systemMedium) {
    ConversationsWidget()
} timeline: {
    ConversationsEntry(date: .now, content: .empty, fetchedAt: .now)
    ConversationsEntry(date: .now, content: .feed(ConversationRow.previewRows), fetchedAt: .now)
    ConversationsEntry(date: .now, content: .feed(ConversationRow.previewRows), fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    ConversationsEntry(date: .now, content: .feed(Array(ConversationRow.previewRows.prefix(1))), fetchedAt: .now)
    ConversationsEntry(date: .now, content: .feed(Array(ConversationRow.previewRows.prefix(1))), fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    ConversationsEntry(date: .now, content: .redacted)
    ConversationsEntry(date: .now, content: .notSignedIn)
    ConversationsEntry(date: .now, content: .unavailable)
}

#Preview("Large", as: .systemLarge) {
    ConversationsWidget()
} timeline: {
    ConversationsEntry(date: .now, content: .empty, fetchedAt: .now)
    ConversationsEntry(date: .now, content: .feed(ConversationRow.previewRows), fetchedAt: .now)
    ConversationsEntry(date: .now, content: .feed(ConversationRow.previewRows), fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    ConversationsEntry(date: .now, content: .feed(Array(ConversationRow.previewRows.prefix(1))), fetchedAt: .now)
    ConversationsEntry(date: .now, content: .feed(Array(ConversationRow.previewRows.prefix(1))), fetchedAt: .now.addingTimeInterval(-7200), isStale: true)
    ConversationsEntry(date: .now, content: .redacted)
    ConversationsEntry(date: .now, content: .notSignedIn)
    ConversationsEntry(date: .now, content: .unavailable)
}

extension ConversationRow {
    /// `previewRows` is the sample list the previews draw, matching the design's own cards so a preview and the mockup can be compared side by side.
    static var previewRows: [ConversationRow] {
        [
            ConversationRow(conversation: ConversationTransferObject(id: "des1gn00", name: "Design", kind: .group, lastActivity: .now.addingTimeInterval(-240), avatarVersion: "v1"), unreadCount: 3, hasUnreadMention: false, lastMessage: "Alice: can you review the new icons?"),
            ConversationRow(conversation: ConversationTransferObject(id: "al1ce000", name: "Alice Adams", kind: .oneToOne, lastActivity: .now.addingTimeInterval(-720), avatarVersion: "v1"), unreadCount: 1, hasUnreadMention: true, lastMessage: "See you at nine"),
            ConversationRow(conversation: ConversationTransferObject(id: "bu1ld000", name: "Build & Release", kind: .group, lastActivity: .now.addingTimeInterval(-2460), avatarVersion: "v2"), unreadCount: 0, hasUnreadMention: false),
            ConversationRow(conversation: ConversationTransferObject(id: "n0te5elf", name: "Note to self", kind: .noteToSelf, lastActivity: .now.addingTimeInterval(-3600), avatarVersion: "v1"), unreadCount: 12, hasUnreadMention: false, lastMessage: "Remember to water the plants"),
            ConversationRow(conversation: ConversationTransferObject(id: "supp0rt0", name: "Support", kind: .publicConversation, lastActivity: .now.addingTimeInterval(-5400), avatarVersion: "v1"), unreadCount: 0, hasUnreadMention: false),
            ConversationRow(conversation: ConversationTransferObject(id: "lea d000", name: "Leadership", kind: .group, lastActivity: .now.addingTimeInterval(-7200), avatarVersion: "v3"), unreadCount: 1, hasUnreadMention: true),
            ConversationRow(conversation: ConversationTransferObject(id: "hr00m000", name: "HR", kind: .group, lastActivity: .now.addingTimeInterval(-86400), avatarVersion: "v1"), unreadCount: 0, hasUnreadMention: false),
            ConversationRow(conversation: ConversationTransferObject(id: "f1nance0", name: "Finance", kind: .group, lastActivity: .now.addingTimeInterval(-90000), avatarVersion: "v1"), unreadCount: 5, hasUnreadMention: false, lastMessage: "The invoice went out this morning"),
            ConversationRow(conversation: ConversationTransferObject(id: "it0ps000", name: "IT Ops", kind: .group, lastActivity: .now.addingTimeInterval(-172_800), avatarVersion: "v1"), unreadCount: 0, hasUnreadMention: false),
            ConversationRow(conversation: ConversationTransferObject(id: "sale5000", name: "Sales", kind: .group, lastActivity: .now.addingTimeInterval(-259_200), avatarVersion: "v2"), unreadCount: 2, hasUnreadMention: false),
        ]
    }
}
