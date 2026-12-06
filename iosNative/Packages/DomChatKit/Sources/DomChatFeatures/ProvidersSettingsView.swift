import SwiftUI
import DomChatContracts

public struct ProvidersSettingsView: View {
    private let settingsStore: any SettingsStoring
    private let keychain: any KeychainStoring
    private let haptics: any HapticPerforming

    @State private var editingProviderIndex: Int? = nil

    public init(
        settingsStore: any SettingsStoring,
        keychain: any KeychainStoring,
        haptics: any HapticPerforming
    ) {
        self.settingsStore = settingsStore
        self.keychain = keychain
        self.haptics = haptics
    }

    public var body: some View {
        List {
            Section("Active Default Model") {
                ForEach(settingsStore.providers) { provider in
                    ForEach(provider.models) { model in
                        let isSelected = settingsStore.selectedChatModelId == model.id
                        Button {
                            settingsStore.selectedChatModelId = model.id
                            haptics.perform(.tick, enabled: settingsStore.displaySetting.enableUIHaptics)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(model.displayName)
                                        .foregroundStyle(.primary)
                                    Text("\(provider.name) · \(model.contextWindowTokens / 1000)k ctx")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                }
            }

            Section("Configured Providers") {
                ForEach(Array(settingsStore.providers.enumerated()), id: \.element.id) { idx, provider in
                    Button {
                        editingProviderIndex = idx
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(provider.name)
                                    .foregroundStyle(.primary)
                                Text(provider.baseURL)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            let hasKey = !(keychain.loadSecret(forKey: "provider.\(provider.id.uuidString)") ?? "").isEmpty
                            Text(hasKey ? "Key Saved" : "No Key")
                                .font(.caption)
                                .foregroundStyle(hasKey ? .green : .orange)
                        }
                    }
                }
            }
        }
        .navigationTitle("Providers & Models")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: Binding(
            get: { editingProviderIndex != nil },
            set: { if !$0 { editingProviderIndex = nil } }
        )) {
            if let idx = editingProviderIndex, idx < settingsStore.providers.count {
                ProviderDetailSheet(
                    provider: Binding(
                        get: { settingsStore.providers[idx] },
                        set: { settingsStore.providers[idx] = $0 }
                    ),
                    keychain: keychain,
                    onDone: { editingProviderIndex = nil }
                )
            }
        }
    }
}

private struct ProviderDetailSheet: View {
    @Binding var provider: AIProviderConfig
    let keychain: any KeychainStoring
    let onDone: () -> Void

    @State private var apiKeyInput: String = ""
    @State private var customModelId: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Connection") {
                    TextField("Name", text: $provider.name)
                    TextField("Base URL", text: $provider.baseURL)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    if provider.kind == .openai {
                        TextField("Chat Path", text: $provider.chatPath)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    }
                    SecureField("API Key (stored in iOS Keychain)", text: $apiKeyInput)
                }

                Section("Models") {
                    ForEach(provider.models) { m in
                        Text("\(m.displayName) (\(m.modelId))")
                    }
                    .onDelete { offsets in
                        provider.models.remove(atOffsets: offsets)
                    }

                    HStack {
                        TextField("Add model ID (e.g. deepseek-chat)", text: $customModelId)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        Button("Add") {
                            let trimmed = customModelId.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            provider.models.append(AIModel(modelId: trimmed, displayName: trimmed))
                            customModelId = ""
                        }
                    }
                }
            }
            .navigationTitle(provider.name)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                apiKeyInput = keychain.loadSecret(forKey: "provider.\(provider.id.uuidString)") ?? ""
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        try? keychain.saveSecret(apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "provider.\(provider.id.uuidString)")
                        onDone()
                    }
                }
            }
        }
    }
}
