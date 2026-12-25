// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import ServiceManagement

/// `OpenAtLoginOutcome` is what switching "Open at Login" on or off came to, judged by what macOS reports afterwards rather than by whether the request threw, since asking for what is already the case throws as well.
enum OpenAtLoginOutcome {
    /// `done` means Cirruscope now opens at login, or no longer does, as the user asked.
    case done

    /// `needsApproval` means macOS wants the user's approval first, which only System Settings can give.
    case needsApproval

    /// `refused` means macOS did not do what the user asked.
    case refused

    init(wanted: Bool, status: SMAppService.Status) {
        if wanted == (status == .enabled) {
            self = .done
        } else if status == .requiresApproval {
            self = .needsApproval
        } else {
            self = .refused
        }
    }
}
