// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import os
import Rainmaker

/// `SingleNote` fetches one note in full — the one case a widget needs the text for — prepared for a widget to draw.
enum SingleNote {
    /// `Outcome` is the closed set of results a fetch can have, carrying the note only in the one case where there is one to carry.
    enum Outcome: Sendable {
        /// `fetched` carries the full note, including its content, and the account it was fetched as.
        case fetched(Note, account: ServerAccount)

        /// `noAccount` reports that the Keychain holds no usable credentials, so there is no server to ask.
        case noAccount

        /// `unavailable` reports that the Notes app no longer answers: it is absent, or serves too old an API.
        case unavailable

        /// `notFound` reports that the server answered the note's endpoint with `404`, so the configured note itself is gone.
        case notFound

        /// `credentialsRejected` reports that the stored app password was refused, so it has been revoked on the server.
        case credentialsRejected

        /// `cancelled` reports that the fetch was cancelled before it finished.
        case cancelled

        /// `unreachable` reports every other failure, treated as transient.
        case unreachable
    }

    /// `logger` records every fetch under the `SingleNote` category.
    static let logger = Logger(for: SingleNote.self)

    /// `fetch(id:reason:)` asks the connected server for the note `id` names, content included, and reports what came back.
    ///
    /// The caller must check `Note.hasError` before drawing `content`: a note the server could not read is still returned, with the failure message in its place.
    static func fetch(id: Int, reason: StaticString) async -> Outcome {
        let started = ContinuousClock.now

        logger.notice("Fetching note \(id, privacy: .public) (\(reason))")

        guard let account = RecentNotes.account(reason: reason) else {
            return .noAccount
        }

        guard let server = ServerConnection.authenticated(address: account.server, session: ServerConnection.widgetSession) else {
            logger.notice("No credentials are stored for the configured account, so there is nothing to fetch (\(reason))")
            return .noAccount
        }

        do {
            let note = try await server.note(id)

            logger.notice("Fetched note \(id, privacy: .public) in \(Self.milliseconds(since: started), privacy: .public) ms (\(reason))")

            return .fetched(note, account: account)
        } catch is CancellationError {
            logger.error("Fetching note \(id, privacy: .public) was cancelled after \(Self.milliseconds(since: started), privacy: .public) ms (\(reason))")
            return .cancelled
        } catch let error as URLError where error.code == .cancelled {
            logger.error("Fetching note \(id, privacy: .public) was cancelled by the URL session after \(Self.milliseconds(since: started), privacy: .public) ms (\(reason))")
            return .cancelled
        } catch RainmakerError.appUnavailable, RainmakerError.unsupportedAPIVersion {
            logger.notice("The Notes app is unavailable after \(Self.milliseconds(since: started), privacy: .public) ms (\(reason))")
            return .unavailable
        } catch RainmakerError.notFound {
            logger.notice("Note \(id, privacy: .public) is not on the server anymore after \(Self.milliseconds(since: started), privacy: .public) ms (\(reason))")
            return .notFound
        } catch RainmakerError.credentialsRequired, RainmakerError.unexpectedStatus(code: 401) {
            logger.notice("The stored app password was rejected after \(Self.milliseconds(since: started), privacy: .public) ms (\(reason))")
            return .credentialsRejected
        } catch {
            logger.notice("Could not fetch note \(id, privacy: .public) after \(Self.milliseconds(since: started), privacy: .public) ms (\(reason)): \(error.localizedDescription, privacy: .public)")
            return .unreachable
        }
    }

    /// `milliseconds(since:)` is how long ago `start` was, in whole milliseconds, for the duration every line above carries.
    private static func milliseconds(since start: ContinuousClock.Instant) -> Int {
        Int(start.duration(to: .now) / .milliseconds(1))
    }
}
