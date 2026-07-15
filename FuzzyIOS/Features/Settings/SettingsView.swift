import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var draft = AppSettings.defaults
    @State private var showingEraseConfirmation = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Privacy") {
                    LabeledContent("Document storage") {
                        Label("On device", systemImage: "iphone.gen3")
                            .foregroundStyle(FuzzyTheme.accent)
                    }
                    Toggle("Haptic feedback", isOn: $draft.hapticsEnabled)
                    Toggle("Include passage text in exports", isOn: $draft.includeSensitiveTextInExports)
                    Text("Fuzzy copies imported files into its private app container. No source document leaves this device in this build.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("AI") {
                    LabeledContent("Current mode", value: draft.aiMode.label)
                    Label("Answers are deterministic and use only local indexed passages.", systemImage: "lock.shield")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    NavigationLink("Provider setup") {
                        ProviderSetupView()
                    }
                }

                Section("Fuzzy Sync") {
                    LabeledContent("Status", value: "Off")
                    LabeledContent("Local operations", value: "\(model.pendingSyncOperationCount)")
                    Text("Reading positions, highlights, notes, and review events already enter an on-device operation queue. No account or backend is connected yet.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Local data") {
                    Button("Erase all local data", role: .destructive) {
                        showingEraseConfirmation = true
                    }
                }

                Section("About") {
                    LabeledContent("Version", value: "0.2.0 MVP")
                    Link("Privacy and product requirements", destination: URL(string: "https://github.com/gangisettyrushil10/fuzzy-ios")!)
                }
            }
            .navigationTitle("Settings")
            .onAppear { draft = model.settings }
            .onChange(of: draft) { _, newValue in
                Task { await model.updateSettings(newValue) }
            }
            .confirmationDialog(
                "Erase all Fuzzy data?",
                isPresented: $showingEraseConfirmation,
                titleVisibility: .visible
            ) {
                Button("Erase documents and reading memory", role: .destructive) {
                    Task { await model.deleteAllLocalData() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes imported files, passages, highlights, review history, settings, and queued sync operations from this device.")
            }
        }
    }
}

private struct ProviderSetupView: View {
    var body: some View {
        List {
            Section {
                Label("Offline mock is active", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(FuzzyTheme.accent)
                Text("This mode makes no network requests and always shows the passages used for an answer.")
                    .foregroundStyle(.secondary)
            }
            Section("Bring your own key") {
                Text("Provider credentials and hosted AI are intentionally unavailable until request disclosure, Keychain storage, and deletion controls are implemented end to end.")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("AI Provider")
    }
}

#Preview {
    SettingsView()
        .environmentObject(AppModel.preview)
}
