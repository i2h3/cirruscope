// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import os
import Rainmaker

/// `RecentNotes` fetches the note summaries of the connected server, prepared for a widget to draw.
enum RecentNotes {
    /// `Outcome` is the closed set of results a fetch can have, carrying the prepared rows only in the one case where there are any to carry.
    enum Outcome: Sendable {
        /// `fetched` carries the notes to draw, which is the empty array when the server lists no note — a success rather than a failure — and the account they were fetched as.
        case fetched([NoteTransferObject], account: ServerAccount)

        /// `noAccount` reports that the Keychain holds no usable credentials, so there is no server to ask.
        case noAccount

        /// `endpointUnavailable` reports that the instance offers no usable Notes app: the notes endpoint answered `404`, or the app is installed but serves too old an API.
        case endpointUnavailable

        /// `credentialsRejected` reports that the stored app password was refused, so it has been revoked on the server.
        case credentialsRejected

        /// `cancelled` reports that the fetch was cancelled before it finished, which is what a timeline refresh running out of its allotted time looks like from in here.
        case cancelled

        /// `unreachable` reports every other failure, all of which are treated as transient — and which the widget draws as its stale state, keeping the rows it last had.
        case unreachable
    }

    /// `logger` records every fetch under the `RecentNotes` category.
    static let logger = Logger(for: RecentNotes.self)

    /// `fetch(reason:)` asks the connected server for its note summaries — metadata only, never note text — and reports what came back.
    static func fetch(reason: StaticString) async -> Outcome {
        let started = ContinuousClock.now

        logger.notice("Fetching recent note summaries (\(reason))")

        guard let account = Self.account(reason: reason) else {
            return .noAccount
        }

        guard let server = ServerConnection.authenticated(address: account.server, session: ServerConnection.widgetSession) else {
            logger.notice("No credentials are stored for the configured account, so there is nothing to fetch (\(reason))")
            return .noAccount
        }

        do {
            let changes = try await server.noteSummaries(changedSince: .distantPast)
            let notes = changes.changed.map { summary in
                NoteTransferObject(id: summary.id, title: summary.title, category: summary.category, isFavorite: summary.isFavorite, isReadOnly: summary.isReadOnly, modification: summary.modification)
            }

            logger.notice("Fetched \(notes.count, privacy: .public) note summar(ies) in \(Self.milliseconds(since: started), privacy: .public) ms (\(reason))")

            return .fetched(notes, account: account)
        } catch is CancellationError {
            logger.error("Fetching note summaries was cancelled after \(Self.milliseconds(since: started), privacy: .public) ms (\(reason))")
            return .cancelled
        } catch let error as URLError where error.code == .cancelled {
            logger.error("Fetching note summaries was cancelled by the URL session after \(Self.milliseconds(since: started), privacy: .public) ms (\(reason))")
            return .cancelled
        } catch RainmakerError.appUnavailable, RainmakerError.unsupportedAPIVersion, RainmakerError.notFound {
            logger.notice("The notes endpoint is absent or too old after \(Self.milliseconds(since: started), privacy: .public) ms (\(reason))")
            return .endpointUnavailable
        } catch RainmakerError.credentialsRequired, RainmakerError.unexpectedStatus(code: 401) {
            logger.notice("The stored app password was rejected after \(Self.milliseconds(since: started), privacy: .public) ms (\(reason))")
            return .credentialsRejected
        } catch {
            logger.notice("Could not fetch note summaries after \(Self.milliseconds(since: started), privacy: .public) ms (\(reason)): \(error.localizedDescription, privacy: .public)")
            return .unreachable
        }
    }

    /// `account(reason:)` is the one configured account, mapping the two "nobody is signed in" shapes onto `nil`: no stored account, or credentials still in the file-based Keychain the app has not moved yet.
    static func account(reason: StaticString) -> ServerAccount? {
        let accounts: [ServerAccount]

        do {
            accounts = try Keychain.storedAccounts()
        } catch {
            logger.error("The Keychain could not be read, so whether an account is configured is unknown (\(reason)): \(error.localizedDescription, privacy: .public)")
            return nil
        }

        guard let account = accounts.first else {
            guard Keychain.holdsFileBasedItems() == false else {
                logger.notice("The credentials are still in the file-based Keychain, which the app has not moved them out of yet (\(reason))")
                return nil
            }

            logger.notice("No account is configured, so there is nothing to fetch (\(reason))")
            return nil
        }

        return account
    }

    /// `milliseconds(since:)` is how long ago `start` was, in whole milliseconds, for the duration every line above carries.
    private static func milliseconds(since start: ContinuousClock.Instant) -> Int {
        Int(start.duration(to: .now) / .milliseconds(1))
    }
}
