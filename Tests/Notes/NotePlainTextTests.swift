// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

@testable import Cirruscope
import Foundation
import Testing

/// `NotePlainTextTests` pins the single-note widget's rule for a note whose first heading repeats the note's title.
struct NotePlainTextTests {
    @Test
    func `a duplicate top-level heading and the whitespace after it are stripped`() {
        let body = "# Shopping\n\n\n  \nFirst line of the note\nSecond line"

        #expect(NotePlainText.removingDuplicateHeading(of: "Shopping", from: body) == "First line of the note\nSecond line")
    }

    @Test
    func `a heading naming something else stays`() {
        let body = "# Other\n\nText"

        #expect(NotePlainText.removingDuplicateHeading(of: "Shopping", from: body) == body)
    }

    @Test
    func `a second-level heading stays`() {
        let body = "## Shopping\n\nText"

        #expect(NotePlainText.removingDuplicateHeading(of: "Shopping", from: body) == body)
    }

    @Test
    func `a note that is only the duplicate heading renders empty`() {
        #expect(NotePlainText.removingDuplicateHeading(of: "Shopping", from: "# Shopping") == "")
        #expect(NotePlainText.removingDuplicateHeading(of: "Shopping", from: "# Shopping\n\n  \n") == "")
    }
}
