import SwiftUI

struct SettingsView: View {
    let changed: () -> Void
    @State private var key = ""
    @State private var hasKey = KeychainStore.containsKey()
    @AppStorage("cloudEnabled") private var enabled = false
    @State private var message: String?
    @State private var failed = false
    @State private var selectionAccess = SelectionPermission.granted

    var body: some View {
        ScrollView {
          VStack(alignment: .leading, spacing: 18) {
            Label("Read Assist settings", systemImage: "book.pages")
                .font(.system(size: 23, weight: .medium, design: .serif))
            VStack(alignment: .leading, spacing: 8) {
                Text("GPT-5.6 Luna").font(.headline)
                Text("Thinking disabled · Streamed answers · No saved reading history")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Label("Use highlighted text directly", systemImage: "cursorarrow.rays").font(.headline)
                Text("Select text in your reading app, then click the floating Read Assist button or press Control–Option–R. Read Assist reads the selection, or performs Copy briefly and restores your clipboard when direct access is unavailable.")
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Label(selectionAccess ? "Accessibility access enabled" : "Accessibility access needed",
                          systemImage: selectionAccess ? "checkmark.circle" : "lock")
                        .font(.caption)
                    Spacer()
                    Button(selectionAccess ? "Open Permissions" : "Enable Access") { SelectionPermission.request() }
                }
                Text("The button appears beside detected text selections while Read Assist is running. Toggle it from the menu-bar icon. Apps that do not expose selections still require the shortcut. Permission is for Read Assist, not Codex. Selection checks follow mouse or keyboard selection gestures; no screen recording or continuous clipboard monitoring is used.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Enable / Refresh Services") {
                    SelectionPermission.refreshServices()
                    failed = false
                    message = "Services refreshed. Your reading app decides whether to include them in its menu. The selected-text shortcut works independently."
                }
                Text("Some apps, including custom book selection menus, don't display third-party Services. Use the selected-text shortcut in those apps.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("OpenAI API key").font(.headline)
                SecureField(hasKey ? "Key saved — enter a replacement if needed" : "Paste your API key here", text: $key)
                    .textFieldStyle(.roundedBorder).accessibilityLabel("OpenAI API key")
                Text("Stored in your Mac's Keychain, never in project files. API usage is billed to your OpenAI account.")
                    .font(.caption).foregroundStyle(.secondary)
                Link("Get an API key", destination: URL(string: "https://platform.openai.com/api-keys")!)
            }
            VStack(alignment: .leading, spacing: 8) {
                Label(enabled ? "OpenAI requests enabled" : "OpenAI requests disabled",
                      systemImage: enabled ? "checkmark.shield" : "lock.shield").fontWeight(.medium)
                Text("Clicking Read Assist or using the selection shortcut sends your selection to OpenAI: one word gets its meaning; multiple words get a passage explanation automatically. Opening the window, pasting text, or invoking a Service only previews text locally until you click Explain.")
                    .font(.callout).foregroundStyle(.secondary)
                Text("Responses are requested with storage disabled. OpenAI's service retention policies still apply.")
                    .font(.caption).foregroundStyle(.secondary)
                Link("OpenAI API data policy", destination: URL(string: "https://developers.openai.com/api/docs/guides/your-data")!)
            }
            if let message {
                Text(message).font(.callout).foregroundStyle(failed ? Color.red : Color.secondary)
            }
            HStack {
                if hasKey {
                    Button("Remove key", role: .destructive) { removeKey() }
                    if enabled { Button("Disable requests") { enabled = false; changed(); message = "Requests disabled."; failed = false } }
                }
                Spacer()
                Button("Save & Enable") { save() }.buttonStyle(.borderedProminent)
                    .disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !hasKey)
            }
            Divider()
            Text("Manual fallback: Copy, then menu-bar icon → Read Copied Text.\nServices settings: System Settings → Keyboard → Keyboard Shortcuts → Services → Text.")
                .font(.caption).foregroundStyle(.secondary)
          }.padding(26)
        }.frame(width: 552, height: 650)
            .onDisappear { key = "" }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                selectionAccess = SelectionPermission.granted
            }
    }

    private func save() {
        do {
            if !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { try KeychainStore.save(key) }
            hasKey = KeychainStore.containsKey()
            guard hasKey else { return }
            key = ""
            enabled = true
            failed = false
            message = "Saved. Select text in your reader and click Read Assist for its explanation."
            changed()
        } catch { failed = true; message = error.localizedDescription }
    }

    private func removeKey() {
        do {
            try KeychainStore.delete()
            key = ""
            hasKey = false
            enabled = false
            failed = false
            message = "API key removed. Requests disabled."
            changed()
        } catch { failed = true; message = error.localizedDescription }
    }
}
