import SwiftUI
import DomChatContracts

public struct ProvidersSettingsView: View {
    private let settingsStore: any SettingsStoring
    private let aiClient: any AIStreamingClientProtocol
    private let keychain: any KeychainStoring
    private let haptics: any HapticPerforming

    @State private var editingProviderId: UUID? = nil

    public init(
        settingsStore: any SettingsStoring,
        aiClient: any AIStreamingClientProtocol,
        keychain: any KeychainStoring,
        haptics: any HapticPerforming
    ) {
        self.settingsStore = settingsStore
        self.aiClient = aiClient
        self.keychain = keychain
        self.haptics = haptics
    }

    private var allModels: [(provider: AIProviderConfig, model: AIModel)] {
        settingsStore.providers.flatMap { p in p.models.map { (p, $0) } }
    }

    public var body: some View {
        List {
            Section("Role Model Assignments") {
                Picker("Chat Model", selection: Binding(
                    get: { settingsStore.selectedChatModelId ?? allModels.first?.model.id ?? UUID() },
                    set: { settingsStore.selectedChatModelId = $0 }
                )) {
                    ForEach(allModels, id: \.model.id) { pair in
                        Text("\(pair.model.displayName) (\(pair.provider.name))").tag(pair.model.id)
                    }
                }

                Picker("Auto-Title Model", selection: Binding(
                    get: { settingsStore.titleModelId },
                    set: { settingsStore.titleModelId = $0 }
                )) {
                    Text("Same as Chat Model").tag(UUID?.none)
                    ForEach(allModels, id: \.model.id) { pair in
                        Text("\(pair.model.displayName) (\(pair.provider.name))").tag(UUID?.some(pair.model.id))
                    }
                }

                Picker("Memory Embedding Model", selection: Binding(
                    get: { settingsStore.embeddingModelId },
                    set: { settingsStore.embeddingModelId = $0 }
                )) {
                    Text("Off (Keyword RAG Only)").tag(UUID?.none)
                    ForEach(allModels, id: \.model.id) { pair in
                        Text("\(pair.model.displayName) (\(pair.provider.name))").tag(UUID?.some(pair.model.id))
                    }
                }

                Picker("Image Generation Model", selection: Binding(
                    get: { settingsStore.imageGenerationModelId },
                    set: { settingsStore.imageGenerationModelId = $0 }
                )) {
                    Text("Default (gpt-image-1)").tag(UUID?.none)
                    ForEach(allModels, id: \.model.id) { pair in
                        Text("\(pair.model.displayName) (\(pair.provider.name))").tag(UUID?.some(pair.model.id))
                    }
                }
            }

            Section("Quick Add Provider Preset") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        presetChip("OpenRouter", kind: .openai, baseURL: "https://openrouter.ai/api/v1", modelId: "deepseek/deepseek-chat-v3-0324")
                        presetChip("DeepSeek", kind: .openai, baseURL: "https://api.deepseek.com/v1", modelId: "deepseek-chat")
                        presetChip("Custom OpenAI", kind: .openai, baseURL: "https://api.openai.com/v1", modelId: "gpt-4o")
                        presetChip("Anthropic", kind: .claude, baseURL: "https://api.anthropic.com/v1", modelId: "claude-sonnet-4-5-20250929")
                        presetChip("Gemini", kind: .google, baseURL: "https://generativelanguage.googleapis.com/v1beta", modelId: "gemini-2.5-pro")
                    }
                }
            }

            Section("Configured Providers (\(settingsStore.providers.count))") {
                ForEach(settingsStore.providers) { provider in
                    Button {
                        editingProviderId = provider.id
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(provider.name)
                                    .foregroundStyle(.primary)
                                Text("\(provider.baseURL) · \(provider.models.count) models")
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
                .onDelete { offsets in
                    settingsStore.providers.remove(atOffsets: offsets)
                }
            }
        }
        .navigationTitle("Providers & Models")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: Binding(
            get: { editingProviderId != nil },
            set: { if !$0 { editingProviderId = nil } }
        )) {
            if let pid = editingProviderId,
               let fallback = settingsStore.providers.first(where: { $0.id == pid }) {
                ProviderDetailSheet(
                    provider: Binding(
                        get: { settingsStore.providers.first(where: { $0.id == pid }) ?? fallback },
                        set: { updated in
                            if let i = settingsStore.providers.firstIndex(where: { $0.id == pid }) {
                                settingsStore.providers[i] = updated
                            }
                        }
                    ),
                    aiClient: aiClient,
                    keychain: keychain,
                    haptics: haptics,
                    hapticsEnabled: settingsStore.displaySetting.enableUIHaptics,
                    onDone: { editingProviderId = nil }
                )
            }
        }
    }

    private func presetChip(_ title: String, kind: ProviderKind, baseURL: String, modelId: String) -> some View {
        Button("+ \(title)") {
            let newModel = AIModel(modelId: modelId, displayName: modelId)
            let p = AIProviderConfig(
                kind: kind,
                name: title,
                enabled: true,
                baseURL: baseURL,
                chatPath: kind == .openai ? "/chat/completions" : (kind == .claude ? "/messages" : "/models"),
                models: [newModel],
                selectedModelId: newModel.id
            )
            settingsStore.providers.append(p)
            haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
        }
        .buttonStyle(.bordered)
        .font(.caption)
    }
}

private struct ProviderDetailSheet: View {
    @Binding var provider: AIProviderConfig
    let aiClient: any AIStreamingClientProtocol
    let keychain: any KeychainStoring
    let haptics: any HapticPerforming
    let hapticsEnabled: Bool
    let onDone: () -> Void

    @State private var apiKeyInput: String = ""
    @State private var poolKeyInput: String = ""
    @State private var customModelId: String = ""
    @State private var headerKeyInput: String = ""
    @State private var headerValueInput: String = ""
    @State private var isFetchingModels = false
    @State private var fetchStatus: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                Section("Connection") {
                    Toggle("Enabled", isOn: $provider.enabled)
                    Picker("Provider Protocol", selection: $provider.kind) {
                        ForEach(ProviderKind.allCases) { kind in
                            Text(kind.displayName).tag(kind)
                        }
                    }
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
                    SecureField("Primary API Key (iOS Keychain)", text: $apiKeyInput)
                }

                Section("API Key Rotation Pool (\(provider.keyPool.count) extra)") {
                    ForEach(provider.keyPool, id: \.self) { keyId in
                        let stored = keychain.loadSecret(forKey: keyId) ?? ""
                        HStack {
                            Text("Backup Key")
                            Spacer()
                            Text(stored.isEmpty ? "empty" : "••••\(stored.suffix(4))")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            try? keychain.deleteSecret(forKey: provider.keyPool[idx])
                        }
                        provider.keyPool.remove(atOffsets: offsets)
                    }

                    HStack {
                        SecureField("Add backup API key", text: $poolKeyInput)
                        Button("Add") {
                            let clean = poolKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            let kid = "provider.\(provider.id.uuidString).pool.\(UUID().uuidString)"
                            try? keychain.saveSecret(clean, forKey: kid)
                            provider.keyPool.append(kid)
                            poolKeyInput = ""
                        }
                    }
                }

                Section("Models (\(provider.models.count))") {
                    Button {
                        Task { await fetchFromEndpoint() }
                    } label: {
                        if isFetchingModels {
                            HStack { ProgressView(); Text("Fetching /models...") }
                        } else {
                            Label("Auto-Fetch Available Models", systemImage: "arrow.clockwise.icloud")
                        }
                    }
                    .disabled(isFetchingModels)

                    if let fetchStatus {
                        Text(fetchStatus).font(.caption).foregroundStyle(.secondary)
                    }

                    ForEach(provider.models) { m in
                        NavigationLink {
                            ModelDetailEditor(model: Binding(
                                get: { provider.models.first(where: { $0.id == m.id }) ?? m },
                                set: { updated in
                                    if let i = provider.models.firstIndex(where: { $0.id == m.id }) {
                                        provider.models[i] = updated
                                    }
                                }
                            ))
                        } label: {
                            VStack(alignment: .leading) {
                                Text(m.displayName)
                                Text("\(m.modelId) · \(m.contextWindowTokens / 1000)k ctx")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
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

                Section("Custom Headers (\(provider.customHeaders.count))") {
                    ForEach(provider.customHeaders.keys.sorted(), id: \.self) { k in
                        HStack {
                            Text(k).font(.caption.monospaced())
                            Spacer()
                            Text(provider.customHeaders[k] ?? "").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    HStack {
                        TextField("Header Name", text: $headerKeyInput)
                        TextField("Value", text: $headerValueInput)
                        Button("Set") {
                            let k = headerKeyInput.trimmingCharacters(in: .whitespaces)
                            guard !k.isEmpty else { return }
                            provider.customHeaders[k] = headerValueInput
                            headerKeyInput = ""; headerValueInput = ""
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

    private func fetchFromEndpoint() async {
        isFetchingModels = true
        fetchStatus = nil
        defer { isFetchingModels = false }
        let key = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let fetched = try await aiClient.fetchModels(provider: provider, apiKey: key)
            let existingIds = Set(provider.models.map(\.modelId))
            let newOnes = fetched.filter { !existingIds.contains($0.modelId) }
            provider.models.append(contentsOf: newOnes)
            fetchStatus = "Added \(newOnes.count) new model(s) (\(fetched.count) total listed)."
            haptics.perform(.success, enabled: hapticsEnabled)
        } catch {
            fetchStatus = error.localizedDescription
            haptics.perform(.error, enabled: hapticsEnabled)
        }
    }
}

private struct ModelDetailEditor: View {
    @Binding var model: AIModel

    var body: some View {
        Form {
            TextField("Display Name", text: $model.displayName)
            TextField("Model ID", text: $model.modelId)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            Stepper("Context Window: \(model.contextWindowTokens / 1000)k", value: $model.contextWindowTokens, in: 4096...2_000_000, step: 4096)
            Toggle("Supports Vision", isOn: $model.supportsVision)
            Toggle("Supports Tools", isOn: $model.supportsTools)
            Toggle("Supports Reasoning", isOn: $model.supportsReasoning)
        }
        .navigationTitle(model.displayName)
    }
}
