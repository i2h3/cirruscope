// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation

/// This extension holds the one order every list of notes is shown in, so that no two of them can disagree about it.
extension Collection<NoteTransferObject> {
    /// `sortedByPriority()` is these notes favourites first, then most recently changed, with the title settling a tie and the identifier settling that.
    func sortedByPriority() -> [NoteTransferObject] {
        sorted { one, other in
            guard one.isFavorite == other.isFavorite else {
                return one.isFavorite
            }

            guard one.modification == other.modification else {
                return one.modification > other.modification
            }

            let comparison = one.title.localizedStandardCompare(other.title)

            return comparison == .orderedSame ? one.id < other.id : comparison == .orderedAscending
        }
    }

    /// `sortedByModification()` is these notes most recently changed first, with the title settling a tie and the identifier settling that.
    ///
    /// The notes list widget sorts by this rather than by `sortedByPriority()`, because the issue asks for last modification, not favourites first.
    func sortedByModification() -> [NoteTransferObject] {
        sorted { one, other in
            guard one.modification == other.modification else {
                return one.modification > other.modification
            }

            let comparison = one.title.localizedStandardCompare(other.title)

            return comparison == .orderedSame ? one.id < other.id : comparison == .orderedAscending
        }
    }

    /// `filtered(byCategory:)` is these notes filed under `category`, or all of them when `category` is `nil` or empty.
    func filtered(byCategory category: String?) -> [NoteTransferObject] {
        guard let category, category.isEmpty == false else {
            return Array(self)
        }

        return filter { $0.category == category }
    }
}
