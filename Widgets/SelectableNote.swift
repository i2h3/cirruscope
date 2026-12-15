// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import AppIntents
import Foundation

/// `SelectableNote` is the note a note widget instance is configured with, as the App Intents value the widget's parameter holds.
///
/// It lives in the widget extension rather than beside `NoteEntity`, because the extension compiles `Core/` and `Widgets/` only, and it is deliberately thinner than that one: the widget's configuration picker needs an identifier and a title, not Spotlight metadata.
struct SelectableNote: AppEntity, Hashable {
    /// `defaultQuery` is the query the system uses to enumerate, resolve, and suggest these values in the widget's configuration picker.
    static let defaultQuery = SelectableNoteQuery()

    /// `typeDisplayRepresentation` is the human-readable name of this value type, shown where the configuration picker names the kind of value.
    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Nextcloud Note")
    }

    /// `note` is the note this value stands for.
    let note: NoteTransferObject

    /// `id` is the note's identifier as a string, stable for the life of the note, which is what a saved widget configuration keeps meaning the same note.
    var id: String {
        String(note.id)
    }

    /// `displayRepresentation` is how a single note appears in the configuration picker.
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(note.title)", subtitle: "Note in Nextcloud Notes")
    }

    /// `init(_:)` bridges a note summary into a selectable value.
    init(_ note: NoteTransferObject) {
        self.note = note
    }
}
