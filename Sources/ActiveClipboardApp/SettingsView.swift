import ActiveClipboardCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollView {
            Form {
            Section("Hotkey") {
                LabeledContent("Current") {
                    Text(model.settings.hotkey.display)
                        .font(.system(.body, design: .monospaced))
                }
                Button(model.isRecordingHotkey ? "Press a shortcut…" : "Change hotkey") {
                    model.isRecordingHotkey = true
                }
                Text("Default is ⌃⇧Space. The panel waits for modifier keys to come up before it pastes back into the previous app.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let warning = model.hotkeyWarning {
                    Text(warning)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section("History") {
                Stepper(value: retentionCount, in: 10...5000, step: 10) {
                    Text("Keep \(model.settings.retentionCount) unpinned clips")
                }
                Stepper(value: retentionDays, in: 1...365) {
                    Text("Drop unpinned clips after \(model.settings.retentionDays) days")
                }
                Stepper(value: sensitiveTTL, in: 30...3600, step: 30) {
                    Text("Expire sensitive clips after \(Int(model.settings.privacy.sensitiveTTL)) seconds")
                }
                Toggle("Restore the previous clipboard after paste", isOn: restoreClipboard)
                Button("Delete unpinned history") {
                    model.clearUnpinnedHistory()
                }
            }

            Section("Privacy denylist") {
                Text("One app name or bundle id per line. Clips from these apps are never stored. Concealed, transient, and auto-generated pasteboard types are always skipped.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $model.denylistText)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 140)
                    .withoutWritingTools()
                Button("Save denylist") {
                    model.applyDenylistText()
                }
            }

            Section("Permissions") {
                Toggle("Launch at login", isOn: launchAtLogin)
                Button("Request Accessibility permission…") {
                    _ = AccessibilityAuth.isTrusted(prompt: true)
                }
                Text("Accessibility is only used to send ⌘V back to the previous app. Without it, Active Clipboard copies the clip and shows “press ⌘V”.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("AI") {
                Toggle("Enable AI actions", isOn: aiEnabled)
                if model.settings.ai.enabled {
                    Picker("Provider", selection: provider) {
                        Text("Ollama").tag(AIProvider.ollama)
                        Text("OpenAI-compatible").tag(AIProvider.openAICompatible)
                    }
                }
                TextField("Endpoint", text: endpoint)
                    .textFieldStyle(.roundedBorder)
                    .withoutWritingTools()
                TextField("Model", text: modelName)
                    .textFieldStyle(.roundedBorder)
                    .withoutWritingTools()
                Text(model.aiStatus(for: model.selectedClip))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Off by default. API keys are not stored. This build never opens a network connection, including when the toggle is on.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("About") {
                Text("Active Clipboard is free software from \(Brand.displayName).")
                Button(Brand.buyMeACoffeeMenuTitle) {
                    model.openBuyMeACoffee()
                }
                .buttonStyle(.link)
                Text(Brand.buyMeACoffeeURL.absoluteString)
                    .font(.caption)
                    .textSelection(.enabled)
                    .foregroundStyle(.secondary)
                Button(Brand.alsoFromMenuTitle) {
                    model.openAlsoFromSkeptacularApps()
                }
                .buttonStyle(.link)
                Text("Coffee and the other \(Brand.displayName) link open in your default browser. Active Clipboard has no network client and does not send clipboard contents with them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
            .formStyle(.grouped)
            .padding(8)
        }
        .frame(minWidth: 520, minHeight: 640)
    }

    private var retentionCount: Binding<Int> {
        Binding(
            get: { model.settings.retentionCount },
            set: { value in model.updateSettings { $0.retentionCount = value } }
        )
    }

    private var retentionDays: Binding<Int> {
        Binding(
            get: { model.settings.retentionDays },
            set: { value in model.updateSettings { $0.retentionDays = value } }
        )
    }

    private var sensitiveTTL: Binding<Double> {
        Binding(
            get: { model.settings.privacy.sensitiveTTL },
            set: { value in model.updateSettings { $0.privacy.sensitiveTTL = value } }
        )
    }

    private var restoreClipboard: Binding<Bool> {
        Binding(
            get: { model.settings.restoreClipboardAfterPaste },
            set: { value in model.updateSettings { $0.restoreClipboardAfterPaste = value } }
        )
    }

    private var launchAtLogin: Binding<Bool> {
        Binding(
            get: { model.settings.launchAtLogin },
            set: { model.setLaunchAtLogin($0) }
        )
    }

    private var aiEnabled: Binding<Bool> {
        Binding(
            get: { model.settings.ai.enabled },
            set: { enabled in
                model.updateSettings { settings in
                    settings.ai.enabled = enabled
                    settings.ai.provider = enabled ? .ollama : .off
                }
            }
        )
    }

    private var provider: Binding<AIProvider> {
        Binding(
            get: { model.settings.ai.provider == .off ? .ollama : model.settings.ai.provider },
            set: { value in
                model.updateSettings { settings in
                    settings.ai.provider = value
                    settings.ai.enabled = true
                }
            }
        )
    }

    private var endpoint: Binding<String> {
        Binding(
            get: { model.settings.ai.endpoint },
            set: { value in model.updateSettings { $0.ai.endpoint = value } }
        )
    }

    private var modelName: Binding<String> {
        Binding(
            get: { model.settings.ai.model },
            set: { value in model.updateSettings { $0.ai.model = value } }
        )
    }
}

private extension View {
    @ViewBuilder
    func withoutWritingTools() -> some View {
        if #available(macOS 15.2, *) {
            self.writingToolsBehavior(.disabled)
        } else {
            self
        }
    }
}
