// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

@testable import Cirruscope
import Foundation
import Testing

/// `WidgetTapRouteTests` covers reading the address a conversations-widget tap hands the app back into the request it stands for: Talk itself, one conversation, and the addresses that are none of these.
struct WidgetTapRouteTests {
    /// `serverAddress` is the instance the cases are connected to.
    private let serverAddress = URL(string: "https://cloud.example.com")!

    /// `pagePath(of:)` is the path of the page `request` opens, or `nil` when the request opens an app rather than a page.
    private func pagePath(of request: EntityOpening.Request) -> String? {
        guard case let .page(target) = request else {
            return nil
        }

        return target.url.path
    }

    @Test
    func `A tap on the widget body opens Talk's root route on the connected server`() throws {
        let request = try #require(WidgetTapRoute.request(for: URL(string: "cirruscope://talk")!, serverAddress: serverAddress))

        #expect(pagePath(of: request) == "/call")
    }

    @Test
    func `A tap on a row opens that conversation on the connected server`() throws {
        let request = try #require(WidgetTapRoute.request(for: URL(string: "cirruscope://conversation/tok3n000")!, serverAddress: serverAddress))

        #expect(pagePath(of: request) == "/call/tok3n000")
    }

    @Test
    func `The tap stays on the server's own origin and subdirectory`() throws {
        let subdirectory = try #require(URL(string: "https://example.com/nextcloud"))
        let request = try #require(WidgetTapRoute.request(for: URL(string: "cirruscope://conversation/tok3n000")!, serverAddress: subdirectory))

        #expect(pagePath(of: request) == "/nextcloud/call/tok3n000")
    }

    @Test
    func `An address on another scheme is not the widget's`() throws {
        #expect(try WidgetTapRoute.request(for: #require(URL(string: "https://example.com/call/tok3n000")), serverAddress: serverAddress) == nil)
    }

    @Test
    func `An address is nothing while no server is connected`() throws {
        #expect(try WidgetTapRoute.request(for: #require(URL(string: "cirruscope://talk")), serverAddress: nil) == nil)
    }

    @Test
    func `A conversation address with more than a token is nothing`() throws {
        #expect(try WidgetTapRoute.request(for: #require(URL(string: "cirruscope://conversation/tok3n000/extra")), serverAddress: serverAddress) == nil)
        #expect(try WidgetTapRoute.request(for: #require(URL(string: "cirruscope://conversation/")), serverAddress: serverAddress) == nil)
    }

    @Test
    func `A token that would climb out of the web root is refused`() throws {
        #expect(try WidgetTapRoute.request(for: #require(URL(string: "cirruscope://conversation/..")), serverAddress: serverAddress) == nil)
    }

    @Test
    func `An unknown host on the widget's scheme is nothing`() throws {
        #expect(try WidgetTapRoute.request(for: #require(URL(string: "cirruscope://elsewhere")), serverAddress: serverAddress) == nil)
    }
}
