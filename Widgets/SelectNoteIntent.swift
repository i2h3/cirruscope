// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import AppIntents

/// `SelectNoteIntent` is the configuration of one note widget instance: which note it shows the beginning of.
struct SelectNoteIntent: WidgetConfigurationIntent {
    /// `title` is the intent's name, required by `AppIntent` even though the intent is never listed anywhere.
    static let title: LocalizedStringResource = "Show note"

    /// `isDiscoverable` keeps the intent out of the Shortcuts app, where it could be saved but never run meaningfully.
    static let isDiscoverable: Bool = false

    /// `note` is the note whose beginning the widget shows, picked in the widget's configuration.
    @Parameter(title: "Note", description: "The note whose beginning the widget shows.")
    var note: SelectableNote?

    /// `init()` is the parameterless initializer `AppIntent` requires; an unconfigured instance has no note, which the provider draws as "No note chosen" until the widget is configured.
    init() {
        self.init(note: nil)
    }

    /// `init(note:)` builds a configuration for one note, which is what a widget recommendation offers.
    init(note: SelectableNote?) {
        self.note = note
    }

    /// `perform()` is never called: `WidgetConfigurationIntent` requires it to return `Never`.
    func perform() async throws -> Never {
        fatalError("A widget configuration intent is never performed.")
    }
}
