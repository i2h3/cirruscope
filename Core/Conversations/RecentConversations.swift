// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import os
import Rainmaker

/// `RecentConversations` fetches the Talk conversations of the connected server, prepared for a widget to draw.
enum RecentConversations {
    /// `Outcome` is the closed set of results a fetch can have, carrying the prepared rows only in the one case where there are any to carry.
    enum Outcome: Sendable {
        /// `fetched` carries the rows to draw, which is the empty array when the server lists no conversation — the widget's "No conversations yet", which is a success rather than a failure — and the account they were fetched as.
        ///
        /// The account travels with the rows so a caller can confirm, once it has acted on them, that it is still the one signed in, credentials and all: signing out and back in to the same server stores new credentials under the same address.
        case fetched([ConversationRow], account: ServerAccount)

        /// `noAccount` reports that the Keychain holds no usable credentials, so there is no server to ask.
        case noAccount

        /// `endpointUnavailable` reports that the instance offers no Talk: the conversations endpoint answered `404`.
        case endpointUnavailable

        /// `credentialsRejected` reports that the stored app password was refused, so it has been revoked on the server.
        case credentialsRejected

        /// `cancelled` reports that the fetch was cancelled before it finished, which is what a timeline refresh running out of its allotted time looks like from in here.
        case cancelled

        /// `unreachable` reports every other failure, all of which are treated as transient — and which the widget draws as its stale state, keeping the rows it last had.
        case unreachable
    }

    /// `logger` records every fetch under the `RecentConversations` category.
    static let logger = Logger(for: RecentConversations.self)

    /// `fetch(reason:)` asks the connected server for its Talk conversations, ordered most recently active first, and reports what came back.
    static func fetch(reason: StaticString) async -> Outcome {
        let started = ContinuousClock.now

        logger.notice("Fetching recent conversations (\(reason))")

        let accounts: [ServerAccount]

        do {
            accounts = try Keychain.storedAccounts()
        } catch {
            logger.error("The Keychain could not be read, so whether an account is configured is unknown (\(reason)): \(error.localizedDescription, privacy: .public)")
            return .unreachable
        }

        guard let account = accounts.first else {
            // The credentials may still be in macOS's file-based Keychain, where the macOS app moves them from on its
            // next launch. Until it has, nothing is known about whether anybody is signed in, so this is not
            // `noAccount`, which would forget the rows the widget last drew.
            guard Keychain.holdsFileBasedItems() == false else {
                logger.notice("The credentials are still in the file-based Keychain, which the app has not moved them out of yet (\(reason))")
                return .unreachable
            }

            logger.notice("No account is configured, so there is nothing to fetch (\(reason))")
            return .noAccount
        }

        guard let server = ServerConnection.authenticated(address: account.server) else {
            logger.notice("No credentials are stored for the configured account, so there is nothing to fetch (\(reason))")
            return .noAccount
        }

        do {
            let entries = try await listEntries(from: server)
            let rows = entries.map(ConversationRow.init).sortedByActivity()

            logger.notice("Fetched \(entries.count, privacy: .public) conversation(s) in \(Self.milliseconds(since: started), privacy: .public) ms (\(reason))")

            return .fetched(rows, account: account)
        } catch is CancellationError {
            logger.error("Fetching recent conversations was cancelled after \(Self.milliseconds(since: started), privacy: .public) ms (\(reason))")
            return .cancelled
        } catch let error as URLError where error.code == .cancelled {
            // `URLSession` reports Swift task cancellation as this rather than as `CancellationError`, and Rainmaker
            // calls `session.data(for:)` directly, so an expiring refresh arrives here rather than above.
            logger.error("Fetching recent conversations was cancelled by the URL session after \(Self.milliseconds(since: started), privacy: .public) ms (\(reason))")
            return .cancelled
        } catch RainmakerError.notFound {
            logger.notice("The conversations endpoint answered 404 after \(Self.milliseconds(since: started), privacy: .public) ms, so the Talk app is absent or disabled (\(reason))")
            return .endpointUnavailable
        } catch RainmakerError.credentialsRequired, RainmakerError.unexpectedStatus(code: 401) {
            logger.notice("The stored app password was rejected after \(Self.milliseconds(since: started), privacy: .public) ms (\(reason))")
            return .credentialsRejected
        } catch {
            logger.notice("Could not fetch recent conversations after \(Self.milliseconds(since: started), privacy: .public) ms (\(reason)): \(error.localizedDescription)")
            return .unreachable
        }
    }

    /// `listEntries(from:)` asks the Talk room endpoint for its raw list, which carries each conversation's last message that Rainmaker's `Conversation` deliberately does not model.
    ///
    /// The request goes through `Server.makeOCSRequest`, the library's own extension point for fields it leaves out, and the response is decoded into `ConversationListResponse` rather than `ConversationsResponse` for that reason.
    private static func listEntries(from server: Server) async throws -> [ConversationListEntry] {
        let request = try server.makeOCSRequest(for: "apps/spreed/api/v4/room", method: .get)
        let (data, urlResponse) = try await URLSession.shared.data(for: request)

        guard let response = urlResponse as? HTTPURLResponse else {
            throw RainmakerError.responseDecodingFailed(reason: "Failed to cast URLResponse to HTTPURLResponse.")
        }

        // The endpoint only exists while the Talk app is installed and enabled, so its absence surfaces as a not found error.
        if response.statusCode == 404 {
            throw RainmakerError.notFound
        }

        guard response.statusCode == 200 else {
            throw RainmakerError.unexpectedStatus(code: response.statusCode)
        }

        let envelope = try JSONDecoder().decode(ConversationListResponse.self, from: data)

        guard envelope.ocs.meta.status == "ok" else {
            throw RainmakerError.responseDecodingFailed(reason: "OCS request failed (\(envelope.ocs.meta.statuscode)): \(envelope.ocs.meta.message ?? "No message.")")
        }

        return envelope.ocs.data
    }

    /// `milliseconds(since:)` is how long ago `start` was, in whole milliseconds, for the duration every line above carries.
    private static func milliseconds(since start: ContinuousClock.Instant) -> Int {
        Int(start.duration(to: .now) / .milliseconds(1))
    }
}
