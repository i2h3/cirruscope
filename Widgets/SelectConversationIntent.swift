// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import AppIntents

/// `SelectConversationIntent` is the configuration of one conversation-messages widget instance: which Talk conversation it shows the latest messages of.
///
/// It is not discoverable as a Shortcut: it exists to be parameterized by the widget's configuration picker, and a saved Shortcut running it would have nothing to open.
struct SelectConversationIntent: WidgetConfigurationIntent {
    /// `title` is the intent's name, required by `AppIntent` even though the intent is never listed anywhere.
    static let title: LocalizedStringResource = "Show conversation"

    /// `isDiscoverable` keeps the intent out of the Shortcuts app, where it could be saved but never run meaningfully.
    static let isDiscoverable: Bool = false

    /// `conversation` is the Talk conversation whose latest messages the widget shows, picked in the widget's configuration.
    @Parameter(title: "Conversation", description: "The Talk conversation whose latest messages the widget shows.")
    var conversation: SelectableConversation?

    /// `init()` is the parameterless initializer `AppIntent` requires; an unconfigured instance has no conversation, which the provider draws as "Conversation unavailable" until the widget is configured.
    init() {
        self.init(conversation: nil)
    }

    /// `init(conversation:)` builds a configuration for one conversation, which is what a widget recommendation offers; the parameter is optional because `WidgetConfigurationIntent` requires every parameter to be.
    init(conversation: SelectableConversation?) {
        self.conversation = conversation
    }

    /// `perform()` is never called: `WidgetConfigurationIntent` requires it to return `Never`, because the intent exists to be parameterized by the widget's configuration, which WidgetKit serves through the timeline provider rather than by running the intent.
    func perform() async throws -> Never {
        fatalError("A widget configuration intent is never performed.")
    }
}
