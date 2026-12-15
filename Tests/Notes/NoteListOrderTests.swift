// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

@testable import Cirruscope
import Foundation
import Testing

/// `NoteListOrderTests` pins the two rules the notes-list widget's list follows: filtered to the configured category, then most recently changed first.
struct NoteListOrderTests {
    private func note(_ id: Int, _ title: String, category: String = "", favorite: Bool = false, at seconds: TimeInterval = 100) -> NoteTransferObject {
        NoteTransferObject(id: id, title: title, category: category, isFavorite: favorite, isReadOnly: false, modification: Date(timeIntervalSince1970: seconds))
    }

    @Test
    func `sortedByModification puts the most recently changed first even when an older note is a favourite`() {
        let sorted = [note(1, "Pinned", favorite: true, at: 100), note(2, "Recent", at: 900)].sortedByModification()

        #expect(sorted.map(\.id) == [2, 1])
    }

    @Test
    func `filtered(byCategory:) keeps only the exact category`() {
        let notes = [note(1, "A", category: "Home"), note(2, "B", category: "Work/Meetings"), note(3, "C", category: "Work")]

        #expect(notes.filtered(byCategory: "Work").map(\.id) == [3])
    }

    @Test
    func `A nil or empty category keeps every note`() {
        let notes = [note(1, "A", category: "Home"), note(2, "B")]

        #expect(notes.filtered(byCategory: nil).map(\.id) == [1, 2])
        #expect(notes.filtered(byCategory: "").map(\.id) == [1, 2])
    }
}
