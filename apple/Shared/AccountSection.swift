import AuthenticationServices
import NookKit
import SwiftUI

extension NookModel {
    /// Signs in through the system web sheet, sharing the browser's cookies so an existing Google login is reused.
    func signIn(with session: WebAuthenticationSession) async {
        await signIn { url, scheme in
            try await session.authenticate(using: url, callbackURLScheme: scheme, preferredBrowserSession: .shared)
        }
    }

    var syncStatusText: String {
        switch syncStatus {
        case .off: "Sync is off until you sign in."
        case .idle: "Synced."
        case .syncing: "Syncing…"
        case .offline: "Offline. Changes are queued."
        case .signedOut: "Signed out. Sign in again to sync."
        case .failed(let m): "Sync failed: \(m)"
        }
    }
}

/// Sign in with Google, or the signed-in account and Sign out. Settings on both platforms.
struct AccountSection: View {
    @Environment(NookModel.self) var model
    @Environment(\.webAuthenticationSession) var webAuthenticationSession

    var body: some View {
        Section {
            if model.signedIn {
                HStack {
                    Text("Google")
                    Spacer()
                    Text(model.account ?? "Signed in")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("auth.account")
                }
                Button("Sign out", role: .destructive) { model.signOut() }
                    .accessibilityIdentifier("auth.signOut")
            } else {
                HStack {
                    Button("Sign in with Google") {
                        Task { await model.signIn(with: webAuthenticationSession) }
                    }
                    .disabled(model.signingIn)
                    .accessibilityIdentifier("auth.signIn")
                    if model.signingIn {
                        Spacer()
                        ProgressView().controlSize(.small)
                    }
                }
                if let error = model.authError {
                    Text(error).font(.footnote).foregroundStyle(.red).accessibilityIdentifier("auth.error")
                }
            }
        } header: {
            Text("Account")
        } footer: {
            Text(model.syncStatusText).accessibilityIdentifier("sync.status")
        }
    }
}
