// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

@testable import Cirruscope
import ServiceManagement
import Testing

/// `OpenAtLoginOutcomeTests` covers `OpenAtLoginOutcome`, which decides whether switching "Open at Login" worked, has to be finished in System Settings, or failed.
///
/// No case asks `SMAppService` itself, since registering would have the developer's Mac open the test host at every login.
struct OpenAtLoginOutcomeTests {
    @Test(arguments: [
        (true, SMAppService.Status.enabled, OpenAtLoginOutcome.done),
        (true, .requiresApproval, .needsApproval),
        (true, .notRegistered, .refused),
        (true, .notFound, .refused),
        (false, .enabled, .refused),
        (false, .requiresApproval, .done),
        (false, .notRegistered, .done),
        (false, .notFound, .done),
    ])
    func `What macOS reports afterwards decides what a switch came to`(wanted: Bool, status: SMAppService.Status, outcome: OpenAtLoginOutcome) {
        #expect(OpenAtLoginOutcome(wanted: wanted, status: status) == outcome)
    }
}
