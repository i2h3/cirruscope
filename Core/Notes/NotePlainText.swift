// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation

/// `NotePlainText` is the one rule for drawing a note as plain text in the single-note widget: a top-level heading that merely repeats the note's title is not note text.
enum NotePlainText {
    /// `removingDuplicateHeading(of:from:)` is `body` without its first line when that line is a top-level Markdown heading carrying `title`, and without every whitespace character after it until the first actual note text.
    ///
    /// The widget adopts the note's title as its own heading, so a note beginning `# Title` with the same `Title` would otherwise show the title twice. A heading naming anything else is note text and stays.
    static func removingDuplicateHeading(of title: String, from body: String) -> String {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let firstNewline = body.firstIndex(where: \.isNewline) else {
            return Self.isDuplicateHeadingLine(body, title: trimmedTitle) ? "" : body
        }

        let firstLine = String(body[..<firstNewline])

        guard Self.isDuplicateHeadingLine(firstLine, title: trimmedTitle) else {
            return body
        }

        var index = body.index(after: firstNewline)

        while index < body.endIndex {
            guard body[index].isWhitespace else {
                return String(body[index...])
            }

            index = body.index(after: index)
        }

        return ""
    }

    /// `isDuplicateHeadingLine(_:title:)` is whether `line` is a top-level Markdown heading whose text is exactly `title`.
    private static func isDuplicateHeadingLine(_ line: String, title: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)

        guard trimmed.hasPrefix("# ") else {
            return false
        }

        return trimmed.dropFirst(2).trimmingCharacters(in: .whitespaces) == title
    }
}
