// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI

/// `ActivityHeaderView` is the line every size of a widget opens with: the widget's name in capitals.
///
/// Shared by the activity and the conversations widget, which differ only in the word drawn. A stale feed says so in the footnote rather than here: a second label beside the heading collides with it on the small card, and the footnote already says the server could not be reached.
struct ActivityHeaderView: View {
    /// `title` is the widget's name, drawn in capitals by the view itself, so translated in sentence case.
    let title: Text

    /// `style` is the resolved appearance to draw in.
    let style: ActivityStyle

    /// `isProminent` is whether the wordmark is drawn in the accent colour, which the design reserves for a widget that has something to say.
    var isProminent: Bool = true

    /// `size` is the scale the header is drawn at, which the design grows from 15 points on macOS to 18 on the large card. The wordmark and its tracking are sized from it.
    var size: CGFloat = 16

    /// `body` draws the header.
    var body: some View {
        title
            .font(.system(size: size * 0.6, weight: .bold))
            .kerning(size * 0.08)
            .foregroundStyle(isProminent ? AnyShapeStyle(style.accent) : style.quaternaryText)
            .textCase(.uppercase)
            // A conversation's name can be longer than the card is wide, and the headline must stay on one line, truncated at the trailing end rather than wrapped.
            .lineLimit(1)
    }
}
