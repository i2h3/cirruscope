// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

@testable import Cirruscope
import Foundation
import Testing
import WebKit

/// `NavigationFailureTests` covers `NavigationFailure`, which decides whether a failed `WebPage` navigation is one the user should be shown and which address a retry reloads.
struct NavigationFailureTests {
    @Test
    func `A cancelled navigation is not presentable`() {
        let error = NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)

        #expect(NavigationFailure.isPresentable(error) == false)
    }

    @Test
    func `A navigation cancelled by a policy decision is not presentable`() {
        // 102 is `WebKitErrorFrameLoadInterruptedByPolicyChange`, which the public `WKError.Code` enum does not name.
        let error = NSError(domain: WKErrorDomain, code: 102)

        #expect(NavigationFailure.isPresentable(error) == false)
    }

    @Test(arguments: [NSURLErrorCannotConnectToHost, NSURLErrorTimedOut, NSURLErrorNetworkConnectionLost])
    func `A load failure is presentable`(code: Int) {
        let error = NSError(domain: NSURLErrorDomain, code: code)

        #expect(NavigationFailure.isPresentable(error) == true)
    }

    @Test
    func `The retry address is the failing URL the error records`() throws {
        let url = try #require(URL(string: "https://cloud.example.com/apps/files/"))
        let error = NSError(domain: NSURLErrorDomain, code: NSURLErrorCannotConnectToHost, userInfo: [NSURLErrorFailingURLErrorKey: url])

        #expect(NavigationFailure.retryURL(for: error) == url)
    }

    @Test
    func `An error naming no failing URL has no retry address`() {
        let error = NSError(domain: NSURLErrorDomain, code: NSURLErrorCannotConnectToHost)

        #expect(NavigationFailure.retryURL(for: error) == nil)
    }
}
