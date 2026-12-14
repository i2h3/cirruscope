// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

@testable import Cirruscope
import Foundation
import Testing

/// `LatestMessagesTests` covers what `LatestMessages` decides about the messages a fetch returns before the widget draws them: which system messages are emoji reactions and stay out of the rows.
struct LatestMessagesTests {
    @Test(arguments: ["reaction", "reaction_deleted", "reaction_revoked"])
    func `A reaction system message is recognized as one`(systemMessage: String) {
        #expect(LatestMessages.isReaction(systemMessage: systemMessage))
    }

    @Test(arguments: ["", "conversation_created", "call_ended"])
    func `An ordinary system message is not a reaction`(systemMessage: String) {
        #expect(LatestMessages.isReaction(systemMessage: systemMessage) == false)
    }
}
