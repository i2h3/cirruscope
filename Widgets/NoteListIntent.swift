// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import AppIntents

/// `NoteListIntent` is the configuration of one notes-list widget instance: which category it lists, or all notes when none is set.
struct NoteListIntent: WidgetConfigurationIntent {
    /// `title` is the intent's name, required by `AppIntent` even though the intent is never listed anywhere.
    static let title: LocalizedStringResource = "Show notes"

    /// `isDiscoverable` keeps the intent out of the Shortcuts app, where it could be saved but never run meaningfully.
    static let isDiscoverable: Bool = false

    /// `category` is the note category the widget lists, or `nil`/empty for every note.
    @Parameter(title: "Category", description: "The note category the widget lists. Leave empty for all notes.")
    var category: String?

    /// `init()` is the parameterless initializer `AppIntent` requires.
    init() {
        category = nil
    }

    /// `init(category:)` builds a configuration for one category.
    init(category: String?) {
        self.category = category
    }

    /// `perform()` is never called: `WidgetConfigurationIntent` requires it to return `Never`.
    func perform() async throws -> Never {
        fatalError("A widget configuration intent is never performed.")
    }
}
