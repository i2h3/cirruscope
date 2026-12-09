// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import Foundation
import WebKit

/// The part of a failed `WebPage` navigation that is the user's to act on: whether the failure is one the app's own navigation decisions did not cause, and which address a retry should reload.
///
/// `WebPage.navigations` reports a failed provisional navigation by throwing `WebPage.NavigationError.failedProvisionalNavigation`, which ends the sequence; the wrapped error is the `NSError` a `WKNavigationDelegate` would have been handed, so the two cancellations the app's own policy decisions produce are filtered the way the Mac's `didFail` handlers filter them.
enum NavigationFailure {
    /// Whether `error` is a failure worth showing to the user, which is any failure but `NSURLErrorCancelled` and WebKit's frame-load-interrupted-by-policy-change, the error a `.cancel` navigation action fails with.
    static func isPresentable(_ error: any Error) -> Bool {
        let nsError = error as NSError

        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled {
            return false
        }

        // `WebKitErrorFrameLoadInterruptedByPolicyChange` (102): a navigation cancelled by one of our own policy decisions. The public `WKError.Code` enum has no case for it.
        if nsError.domain == WKErrorDomain, nsError.code == 102 {
            return false
        }

        return true
    }

    /// The address the failed navigation was loading, as the error records it in `NSURLErrorFailingURLErrorKey`, or `nil` when it names none.
    static func retryURL(for error: any Error) -> URL? {
        (error as NSError).userInfo[NSURLErrorFailingURLErrorKey] as? URL
    }
}
