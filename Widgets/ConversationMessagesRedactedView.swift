// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI

/// `ConversationMessagesRedactedView` is the conversation-messages widget's shape without its content: bars where the messages would be.
///
/// It is what the widget shows before anything has been fetched, and what the system asks for when it wants the outline without the data — on a locked screen, or while the gallery is being browsed. A message row draws no avatar and its actor and text flow as one wrapping text of up to two lines, so the redacted row is one wide bar with a shorter second line, not a circle over a title and a subtitle like the feed widgets draw.
/// The bar widths vary per row and are fixed rather than random. A redacted row that changed width between draws would read as content loading in, which is precisely what it is not.
struct ConversationMessagesRedactedView: View {
    /// `rowCount` is how many placeholder rows to draw, which matches what the size being drawn would really hold.
    let rowCount: Int

    /// `style` is the resolved appearance to draw in.
    let style: ActivityStyle

    /// `widths` are the proportions the design gives the bars, cycled through so successive rows differ as real ones would.
    private let widths: [(first: CGFloat, second: CGFloat)] = [(0.82, 0.56), (0.64, 0.44), (0.74, 0.38)]

    /// `body` draws the rows.
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0 ..< rowCount, id: \.self) { index in
                row(widths[index % widths.count])
                    .frame(maxHeight: .infinity)
            }
        }
    }

    /// `row(_:)` is one redacted message: a wide bar with a shorter second line, the shape of the one text a message row draws, wrapped to its two-line limit.
    private func row(_ width: (first: CGFloat, second: CGFloat)) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            bar(height: 8, fraction: width.first)
            bar(height: 8, fraction: width.second)
        }
    }

    /// `bar(height:fraction:)` is one placeholder bar, sized as a fraction of the width available to it.
    private func bar(height: CGFloat, fraction: CGFloat) -> some View {
        GeometryReader { geometry in
            RoundedRectangle(cornerRadius: height / 2)
                .fill(style.placeholderStrong)
                .frame(width: geometry.size.width * fraction, height: height)
        }
        .frame(height: height + 4)
    }
}
