// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI
import WidgetKit

/// `ConversationAvatarView` is the circle at the head of a conversation row: the conversation's picture, badged with its unread state when it has one.
///
/// Unlike the activity avatar the badge appears only for unread messages — a read conversation carries no marker — and says either how many are unread or, when the account was mentioned, an @.
struct ConversationAvatarView: View {
    /// `row` is the conversation this circle belongs to, which supplies the picture's cache key and the badge's content.
    let row: ConversationRow

    /// `diameter` is the circle's size, which the design varies with the scale the row is drawn at — 21 points on the small and medium cards, 23 on the large one.
    let diameter: CGFloat

    /// `style` is the resolved appearance to draw in.
    let style: ActivityStyle

    /// `serverAddress` is the server the row came from, which the cached picture is stored under, or `nil` when that is not known, which draws the monogram.
    ///
    /// It is handed in by the timeline entry rather than looked up here, for the reason `ActivityAvatarView` records: a view's properties are evaluated on every render and once for each row, and a Keychain read each time was most of what a refresh spent.
    let serverAddress: URL?

    /// `accountName` is the login name the row was fetched as, the other half of the key the cached picture is stored under, or `nil` when that is not known, which draws the monogram.
    let accountName: String?

    /// `renderingMode` is how the system is drawing the widget: full colour on a plain Home Screen, and an accented or vibrant template on a tinted or clear one and on the Lock Screen.
    @Environment(\.widgetRenderingMode)
    private var renderingMode

    /// `badgeDiameter` is the badge's height and minimum width: a one-digit count fills it as a circle, a longer count grows past it in width alone.
    private var badgeDiameter: CGFloat {
        diameter / 1.6
    }

    /// `body` composes the circle and its badge.
    var body: some View {
        circle
            .frame(width: diameter, height: diameter)
            .overlay(alignment: .bottomTrailing) {
                if row.unreadCount > 0 {
                    badge.offset(x: diameter / 4, y: diameter / 4)
                }
            }
            // Without this the badge's overhang is clipped by the row's bounds on the trailing edge of a narrow layout.
            .frame(width: diameter, height: diameter, alignment: .center)
            // Composing the circle and badge as one layer is what lets a punched-out symbol or ring cut through to the
            // glass behind rather than merely erasing back to the fill it sits on.
            .compositingGroup()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityDescription)
    }

    /// `accessibilityDescription` is which conversation the circle is and what its badge states, which the picture and the glyph say nothing about to a screen reader.
    private var accessibilityDescription: String {
        guard row.unreadCount > 0 else {
            return row.name
        }

        if row.hasUnreadMention {
            return "\(row.name), \(String(localized: "mentioned", comment: "Read aloud by VoiceOver after a conversation's name when the account was mentioned among its unread messages, which the widget draws as an @ on the avatar's badge and writes no word for."))"
        }

        return "\(row.name), \(String(localized: "\(row.unreadCount) unread messages", comment: "Read aloud by VoiceOver after a conversation's name, counting the messages unread in it, which the widget draws as a number on the avatar's badge and writes no word for."))"
    }

    /// `isTemplated` is whether the system is tinting the widget to a single colour, which is every mode but full colour.
    private var isTemplated: Bool {
        renderingMode != .fullColor
    }

    /// `circle` is the conversation's picture when one is cached, and the monogram when none is.
    @ViewBuilder
    private var circle: some View {
        if let accountName, let serverAddress, let image = ConversationAvatars.shared.image(forToken: row.id, avatarVersion: row.avatarVersion, accountName: accountName, serverAddress: serverAddress) {
            Image(decorative: image, scale: 1)
                .resizable()
                // Left alone, an accented rendering would flatten the photograph to a solid white disc. Desaturating it
                // maps its luminance to the alpha channel instead, so it reads as the shaded portrait it is. This is an
                // `Image` modifier, so it has to sit before the shape modifiers below turn it into a plain view.
                .widgetAccentedRenderingMode(.desaturated)
                .aspectRatio(contentMode: .fill)
                .clipShape(.circle)
        } else {
            Circle()
                .fill(isTemplated ? Color.white : style.avatarFill(for: row.name))
                .overlay {
                    monogram
                        .foregroundStyle(.white)
                        // On a tinted fill the white monogram would vanish into it, so it is cut out of the disc as
                        // transparency the glass shows through instead.
                        .blendMode(isTemplated ? .destinationOut : .normal)
                }
        }
    }

    /// `monogram` is the conversation name's initials, or a speech bubble standing in where there are none to draw.
    @ViewBuilder
    private var monogram: some View {
        if row.initials.isEmpty {
            Image(systemName: "bubble.left.fill")
                .font(.system(size: diameter * 0.42))
        } else {
            Text(verbatim: row.initials)
                .font(.system(size: diameter * 0.45, weight: .bold))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
    }

    /// `badge` is the unread marker on the circle's corner: an @ for a mention, the unread count otherwise. The number drives the width and is never truncated, so a two-digit count and up grows into a pill at the same font size instead of shrinking to fit a fixed circle.
    private var badge: some View {
        Text(verbatim: row.hasUnreadMention ? "@" : "\(row.unreadCount)")
            .font(.system(size: 8, weight: .heavy))
            .foregroundStyle(.white)
            // The badge sits in an overlay that is proposed only the avatar's width, so without a fixed horizontal
            // size a three-digit count would be truncated with an ellipsis instead of widening the pill.
            .fixedSize(horizontal: true, vertical: false)
            .lineLimit(1)
            // As with the monogram, the glyph is punched out of a tinted badge rather than drawn white on white.
            .blendMode(isTemplated ? .destinationOut : .normal)
            .padding(.horizontal, 3)
            .frame(minWidth: badgeDiameter, minHeight: badgeDiameter)
            .background {
                ZStack {
                    // On a tinted fill the badge and the circle both flatten to the same white and merge where they overlap.
                    // Clearing a ring of the circle beneath the badge restores the separation the drawn ring gives in full colour.
                    if isTemplated {
                        Capsule()
                            .padding(-2)
                            .blendMode(.destinationOut)
                    }

                    Capsule()
                        .fill(isTemplated ? Color.white : style.accent)
                }
            }
            .overlay {
                if !isTemplated {
                    Capsule().strokeBorder(style.cardBackground, lineWidth: 1)
                }
            }
    }
}
