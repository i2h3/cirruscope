// SPDX-FileCopyrightText: 2026 Iva Horn
// SPDX-License-Identifier: MIT

import SwiftUI

/// Shown over the web view when a page load failed, so the user is left with an explanation and a way to retry rather than a blank screen.
struct FailedNavigationView: View {
    /// What the retry button does: re-issue the failed load.
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "wifi.slash")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 48)
                .foregroundStyle(.secondary)

            Text("Server unreachable")
                .font(.headline)

            Text("Check your internet connection and make sure the server is online, then try again.")
                .multilineTextAlignment(.center)

            Button {
                onRetry()
            } label: {
                Label("Retry", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
    }
}

#Preview {
    FailedNavigationView(onRetry: {})
}
