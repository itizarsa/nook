import NookKit
import SwiftUI

/// Sign-in and sync status; the server URL under Advanced.
struct SettingsScreen: View {
    @Environment(NookModel.self) var model
    @Environment(\.dismiss) var dismiss
    @State var url = ""

    var body: some View {
        NavigationStack {
            Form {
                AccountSection()
                Section("Advanced") {
                    TextField("Server URL", text: $url, prompt: Text(SyncSettings.defaultServer.absoluteString))
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit { model.serverURL = url; url = model.serverURL }
                        .accessibilityIdentifier("settings.server")
                }
                AboutSection()
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        if url != model.serverURL { model.serverURL = url }
                        dismiss()
                    }
                    .accessibilityIdentifier("settings.done")
                }
            }
            .onAppear { url = model.serverURL }
        }
    }
}
