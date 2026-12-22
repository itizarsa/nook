import AuthenticationServices
import NookKit
import SwiftUI

extension NookModel {
    /// iPhone: a private web sheet, so no "wants to use … to sign in" prompt and no cookies left behind.
    /// Mac: the default browser, where the owner is already signed in to Google; Access redirects back to `nook://`.
    func signIn(with session: WebAuthenticationSession) async {
        #if os(iOS)
        await signIn { url, scheme in
            try await session.authenticate(using: url, callbackURLScheme: scheme, preferredBrowserSession: .ephemeral)
        }
        #else
        await signIn { url, _ in try await BrowserSignIn.shared.authenticate(url) }
        #endif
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
                        #if os(macOS)
                        Button("Cancel") { BrowserSignIn.shared.cancel() }
                            .accessibilityIdentifier("auth.cancel")
                        #endif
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
