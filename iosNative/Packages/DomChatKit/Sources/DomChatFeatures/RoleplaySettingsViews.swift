import SwiftUI
import AVFoundation
import DomChatContracts
import DomChatDesignSystem

// MARK: - 1. Chats Behavior Settings (`SettingChatsPage`)

public struct ChatsSettingsView: View {
    private let settingsStore: any SettingsStoring
    private let haptics: any HapticPerforming

    public init(settingsStore: any SettingsStoring, haptics: any HapticPerforming) {
        self.settingsStore = settingsStore
        self.haptics = haptics
    }

    private var display: DisplaySetting { settingsStore.displaySetting }

    public var body: some View {
        Form {
            Section("Message Layout") {
                Picker("Message Style", selection: Binding(
                    get: { display.chatMessageStyle },
                    set: { v in settingsStore.updateDisplaySetting { $0.chatMessageStyle = v } }
                )) {
                    ForEach(ChatMessageStyle.allCases) { s in
                        Text(s.displayName).tag(s)
                    }
                }
                Toggle("Show Assistant Bubbles", isOn: Binding(
                    get: { display.showAssistantBubbles },
                    set: { v in settingsStore.updateDisplaySetting { $0.showAssistantBubbles = v } }
                ))
                Toggle("Show Character & Model Header", isOn: Binding(
                    get: { display.showModelName },
                    set: { v in settingsStore.updateDisplaySetting { $0.showModelName = v } }
                ))
                Toggle("Show Token Usage per Message", isOn: Binding(
                    get: { display.showTokenUsage },
                    set: { v in settingsStore.updateDisplaySetting { $0.showTokenUsage = v } }
                ))
                Toggle("Show Context Stack Badges (Lorebooks/Memories)", isOn: Binding(
                    get: { display.showContextStacks },
                    set: { v in settingsStore.updateDisplaySetting { $0.showContextStacks = v } }
                ))
            }

            Section("Behavior") {
                Toggle("New Chat with Generical on Cold Start", isOn: Binding(
                    get: { settingsStore.createNewConversationOnStart },
                    set: { settingsStore.createNewConversationOnStart = $0 }
                ))
                Toggle("Auto-Generate Chat Titles", isOn: Binding(
                    get: { display.autoGenerateChatTitles },
                    set: { v in settingsStore.updateDisplaySetting { $0.autoGenerateChatTitles = v } }
                ))
                Toggle("Auto-Collapse Reasoning Trace After Finish", isOn: Binding(
                    get: { display.autoCloseThinking },
                    set: { v in settingsStore.updateDisplaySetting { $0.autoCloseThinking = v } }
                ))
                Toggle("Haptic on Completion Finished", isOn: Binding(
                    get: { display.enableMessageGenerationHapticEffect },
                    set: { v in settingsStore.updateDisplaySetting { $0.enableMessageGenerationHapticEffect = v } }
                ))
                Stepper(
                    "Default History Window: \(display.defaultTruncateWindow == 0 ? "Unlimited" : "\(display.defaultTruncateWindow) msgs")",
                    value: Binding(
                        get: { display.defaultTruncateWindow },
                        set: { v in settingsStore.updateDisplaySetting { $0.defaultTruncateWindow = v } }
                    ),
                    in: 0...200,
                    step: 10
                )
            }
        }
        .navigationTitle("Chat Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 2. Context Budget Settings (`SettingContextBudgetPage`)

public struct ContextBudgetSettingsView: View {
    private let settingsStore: any SettingsStoring

    public init(settingsStore: any SettingsStoring) {
        self.settingsStore = settingsStore
    }

    private var budget: ContextBudgetConfig { settingsStore.displaySetting.contextBudgetConfig }

    public var body: some View {
        Form {
            Section("Window Limits") {
                Stepper(
                    "Max Context: \(budget.maxContextTokens.formatted()) tok",
                    value: Binding(
                        get: { budget.maxContextTokens },
                        set: { v in settingsStore.updateDisplaySetting { $0.contextBudgetConfig.maxContextTokens = v } }
                    ),
                    in: 4_096...262_144,
                    step: 4_096
                )
                Stepper(
                    "Reserved Output: \(budget.maxResponseTokens.formatted()) tok",
                    value: Binding(
                        get: { budget.maxResponseTokens },
                        set: { v in settingsStore.updateDisplaySetting { $0.contextBudgetConfig.maxResponseTokens = v } }
                    ),
                    in: 256...32_768,
                    step: 256
                )
            }

            Section("Budget Allocation (%)") {
                Stepper(
                    "Character & System: \(budget.characterSystemBudgetPercent)%",
                    value: Binding(
                        get: { budget.characterSystemBudgetPercent },
                        set: { v in settingsStore.updateDisplaySetting { $0.contextBudgetConfig.characterSystemBudgetPercent = v } }
                    ),
                    in: 5...60,
                    step: 5
                )
                Stepper(
                    "Chat History: \(budget.chatHistoryBudgetPercent)%",
                    value: Binding(
                        get: { budget.chatHistoryBudgetPercent },
                        set: { v in settingsStore.updateDisplaySetting { $0.contextBudgetConfig.chatHistoryBudgetPercent = v } }
                    ),
                    in: 20...85,
                    step: 5
                )
                Stepper(
                    "Memory & Lorebooks: \(budget.memoryLorebookBudgetPercent)%",
                    value: Binding(
                        get: { budget.memoryLorebookBudgetPercent },
                        set: { v in settingsStore.updateDisplaySetting { $0.contextBudgetConfig.memoryLorebookBudgetPercent = v } }
                    ),
                    in: 5...50,
                    step: 5
                )
            }

            Section("Overflow Handling") {
                Toggle("Auto-Prune Overflow History", isOn: Binding(
                    get: { budget.autoPruneOverflow },
                    set: { v in settingsStore.updateDisplaySetting { $0.contextBudgetConfig.autoPruneOverflow = v } }
                ))
            }
        }
        .navigationTitle("Context Budget")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 3. Roleplay Optimizations Settings (`SettingRpOptimizationsPage`)

public struct RpOptimizationsSettingsView: View {
    private let settingsStore: any SettingsStoring

    @State private var newPattern: String = "*"
    @State private var newHex: String = "#90EE90"

    public init(settingsStore: any SettingsStoring) {
        self.settingsStore = settingsStore
    }

    private var display: DisplaySetting { settingsStore.displaySetting }

    public var body: some View {
        Form {
            Section("Assistant Prefill") {
                Toggle("Enable RP Assistant Prefill", isOn: Binding(
                    get: { display.rpPrefillEnabled },
                    set: { v in settingsStore.updateDisplaySetting { $0.rpPrefillEnabled = v } }
                ))
                if display.rpPrefillEnabled {
                    TextField("Prefill text (supports {{char}}, {{user}})", text: Binding(
                        get: { display.rpPrefillText },
                        set: { v in settingsStore.updateDisplaySetting { $0.rpPrefillText = v } }
                    ), axis: .vertical)
                    .lineLimit(2...5)
                }
            }

            Section("Continue & Impersonate Prompts") {
                VStack(alignment: .leading) {
                    Text("Continue Instruction").font(.caption).foregroundStyle(.secondary)
                    TextField("Continue prompt", text: Binding(
                        get: { display.rpContinuePrompt },
                        set: { v in settingsStore.updateDisplaySetting { $0.rpContinuePrompt = v } }
                    ), axis: .vertical)
                }
                VStack(alignment: .leading) {
                    Text("Impersonate Instruction").font(.caption).foregroundStyle(.secondary)
                    TextField("Impersonate prompt", text: Binding(
                        get: { display.rpImpersonatePrompt },
                        set: { v in settingsStore.updateDisplaySetting { $0.rpImpersonatePrompt = v } }
                    ), axis: .vertical)
                }
            }

            Section("Custom Roleplay Delimiter Colors (\(display.rpStyleRules.count))") {
                HStack {
                    TextField("Delimiter", text: $newPattern)
                        .frame(width: 80)
                    TextField("Hex Color", text: $newHex)
                    Button("Add") {
                        let p = newPattern.trimmingCharacters(in: .whitespaces)
                        guard !p.isEmpty else { return }
                        let rule = RpStyleRule(pattern: p, colorHex: newHex)
                        settingsStore.updateDisplaySetting { $0.rpStyleRules.append(rule) }
                    }
                }

                ForEach(display.rpStyleRules) { rule in
                    HStack {
                        Circle()
                            .fill(Color(cssHex: rule.colorHex) ?? .green)
                            .frame(width: 14, height: 14)
                        Text(rule.pattern)
                            .font(.subheadline.monospaced())
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { settingsStore.displaySetting.rpStyleRules.first(where: { $0.id == rule.id })?.enabled ?? rule.enabled },
                            set: { val in
                                settingsStore.updateDisplaySetting { d in
                                    if let i = d.rpStyleRules.firstIndex(where: { $0.id == rule.id }) {
                                        d.rpStyleRules[i].enabled = val
                                    }
                                }
                            }
                        ))
                        .labelsHidden()
                    }
                }
                .onDelete { offsets in
                    settingsStore.updateDisplaySetting { $0.rpStyleRules.remove(atOffsets: offsets) }
                }
            }
        }
        .navigationTitle("RP Optimizations")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 4. Global Prompt Injections (`SettingPromptInjectionsPage`)

public struct PromptInjectionsSettingsView: View {
    private let settingsStore: any SettingsStoring
    @State private var showAdd = false
    @State private var name = ""
    @State private var content = ""
    @State private var role: PresetBlockRole = .system
    @State private var depth = 0

    public init(settingsStore: any SettingsStoring) {
        self.settingsStore = settingsStore
    }

    public var body: some View {
        List {
            Section {
                Button { showAdd = true } label: {
                    Label("Add Global Depth Injection", systemImage: "plus.circle")
                }
            } footer: {
                Text("Injected at the configured depth (0 = bottom of history) across every roleplay chat.")
            }

            Section("Active Injections (\(settingsStore.globalPromptInjections.count))") {
                ForEach(settingsStore.globalPromptInjections) { inj in
                    HStack(spacing: 10) {
                        NavigationLink {
                            PromptInjectionEditor(injection: Binding(
                                get: { settingsStore.globalPromptInjections.first(where: { $0.id == inj.id }) ?? inj },
                                set: { updated in
                                    if let i = settingsStore.globalPromptInjections.firstIndex(where: { $0.id == inj.id }) {
                                        settingsStore.globalPromptInjections[i] = updated
                                    }
                                }
                            ))
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(inj.name).font(.subheadline.weight(.semibold))
                                Text("\(inj.role.rawValue.uppercased()) · Depth \(inj.depth)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Toggle("", isOn: Binding(
                            get: { settingsStore.globalPromptInjections.first(where: { $0.id == inj.id })?.enabled ?? inj.enabled },
                            set: { val in
                                if let i = settingsStore.globalPromptInjections.firstIndex(where: { $0.id == inj.id }) {
                                    settingsStore.globalPromptInjections[i].enabled = val
                                }
                            }
                        ))
                        .labelsHidden()
                    }
                }
                .onDelete { offsets in
                    settingsStore.globalPromptInjections.remove(atOffsets: offsets)
                }
            }
        }
        .navigationTitle("Prompt Injections")
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    TextField("Name (e.g. Author's Note)", text: $name)
                    Picker("Role", selection: $role) {
                        Text("System").tag(PresetBlockRole.system)
                        Text("User").tag(PresetBlockRole.user)
                        Text("Assistant").tag(PresetBlockRole.assistant)
                    }
                    Stepper("Depth from End: \(depth)", value: $depth, in: 0...20)
                    TextField("Prompt Content (macros supported)", text: $content, axis: .vertical)
                        .lineLimit(4...10)
                }
                .navigationTitle("New Injection")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Add") {
                            let inj = PromptInjection(
                                name: name.isEmpty ? "Injection" : name,
                                content: content,
                                role: role,
                                depth: depth
                            )
                            settingsStore.globalPromptInjections.append(inj)
                            name = ""; content = ""; depth = 0
                            showAdd = false
                        }
                        .disabled(content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }
}

private struct PromptInjectionEditor: View {
    @Binding var injection: PromptInjection

    var body: some View {
        Form {
            TextField("Name", text: $injection.name)
            Toggle("Enabled", isOn: $injection.enabled)
            Picker("Role", selection: $injection.role) {
                Text("System").tag(PresetBlockRole.system)
                Text("User").tag(PresetBlockRole.user)
                Text("Assistant").tag(PresetBlockRole.assistant)
            }
            Stepper("Depth: \(injection.depth)", value: $injection.depth, in: 0...25)
            TextField("Content", text: $injection.content, axis: .vertical)
                .lineLimit(4...12)
        }
        .navigationTitle(injection.name)
    }
}

// MARK: - 5. Voice & Cloud TTS Settings (`SettingTTSPage`)

public struct TTSSettingsView: View {
    private let settingsStore: any SettingsStoring
    private let keychain: any KeychainStoring
    private let speechSynthesizer: any SpeechSynthesizing

    @State private var editingProviderId: UUID? = nil

    public init(
        settingsStore: any SettingsStoring,
        keychain: any KeychainStoring,
        speechSynthesizer: any SpeechSynthesizing
    ) {
        self.settingsStore = settingsStore
        self.keychain = keychain
        self.speechSynthesizer = speechSynthesizer
    }

    private var display: DisplaySetting { settingsStore.displaySetting }

    public var body: some View {
        List {
            Section("Playback & Tuning") {
                Picker("Autoplay Mode", selection: Binding(
                    get: { display.ttsAutoplayMode },
                    set: { v in settingsStore.updateDisplaySetting { $0.ttsAutoplayMode = v } }
                )) {
                    ForEach(TtsAutoplayMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(format: "Speech Rate (%.2f)", display.ttsSpeechRate))
                    DomChatSlider(
                        value: Binding(get: { display.ttsSpeechRate }, set: { v in settingsStore.updateDisplaySetting { $0.ttsSpeechRate = v } }),
                        in: 0.25...0.75,
                        step: 0.05,
                        display: display,
                        valueFormatter: { String(format: "%.2f", $0) }
                    )
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(format: "Voice Pitch (%.2fx)", display.ttsPitch))
                    DomChatSlider(
                        value: Binding(get: { display.ttsPitch }, set: { v in settingsStore.updateDisplaySetting { $0.ttsPitch = v } }),
                        in: 0.7...1.5,
                        step: 0.05,
                        display: display,
                        valueFormatter: { String(format: "%.2fx", $0) }
                    )
                }
                Button {
                    let prov = settingsStore.activeTTSProvider()
                    let key = prov.flatMap { keychain.loadSecret(forKey: "tts.\($0.id.uuidString)") }
                    speechSynthesizer.speak("DomChat native voice test ready.", provider: prov, apiKey: key, rate: display.ttsSpeechRate, pitch: display.ttsPitch)
                } label: {
                    Label("Test Active Voice", systemImage: "play.circle.fill")
                }
            }

            Section("TTS Providers") {
                ForEach(settingsStore.ttsProviders) { prov in
                    HStack {
                        Button {
                            settingsStore.activeTTSProviderId = prov.id
                        } label: {
                            HStack {
                                Image(systemName: settingsStore.activeTTSProvider()?.id == prov.id ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(.tint)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(prov.name).foregroundStyle(.primary)
                                    Text("\(prov.kind.displayName) · Voice: \(prov.voiceId)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        Spacer()
                        Button("Configure") { editingProviderId = prov.id }
                            .font(.caption)
                            .buttonStyle(.bordered)
                    }
                }
            }
        }
        .navigationTitle("Voice & TTS")
        .sheet(isPresented: Binding(
            get: { editingProviderId != nil },
            set: { if !$0 { editingProviderId = nil } }
        )) {
            if let pid = editingProviderId,
               let fallback = settingsStore.ttsProviders.first(where: { $0.id == pid }) {
                TTSProviderDetailSheet(
                    provider: Binding(
                        get: { settingsStore.ttsProviders.first(where: { $0.id == pid }) ?? fallback },
                        set: { updated in
                            if let i = settingsStore.ttsProviders.firstIndex(where: { $0.id == pid }) {
                                settingsStore.ttsProviders[i] = updated
                            }
                        }
                    ),
                    keychain: keychain,
                    onDone: { editingProviderId = nil }
                )
            }
        }
    }
}

private struct TTSProviderDetailSheet: View {
    @Binding var provider: TTSProviderConfig
    let keychain: any KeychainStoring
    let onDone: () -> Void
    @State private var apiKey = ""

    private var systemVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") }
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Display Name", text: $provider.name)
                if provider.kind == .system {
                    Picker("System Voice", selection: $provider.voiceId) {
                        ForEach(systemVoices, id: \.identifier) { voice in
                            Text("\(voice.name) (\(voice.language))").tag(voice.identifier)
                        }
                    }
                } else {
                    TextField("Base URL", text: $provider.baseURL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    TextField("Model ID", text: $provider.modelId)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    SecureField("API Key (Keychain)", text: $apiKey)
                    TextField("Voice ID / Identifier", text: $provider.voiceId)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }
            }
            .navigationTitle(provider.name)
            .onAppear {
                apiKey = keychain.loadSecret(forKey: "tts.\(provider.id.uuidString)") ?? ""
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        try? keychain.saveSecret(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "tts.\(provider.id.uuidString)")
                        onDone()
                    }
                }
            }
        }
    }
}

// MARK: - 6. About DomChat (`SettingAboutPage`)

public struct AboutSettingsView: View {
    private let settingsStore: any SettingsStoring
    private let onReplayOnboarding: () -> Void

    public init(settingsStore: any SettingsStoring, onReplayOnboarding: @escaping () -> Void) {
        self.settingsStore = settingsStore
        self.onReplayOnboarding = onReplayOnboarding
    }

    public var body: some View {
        List {
            Section("DomChat Native iOS") {
                LabeledContent("Version", value: "1.1.0 (Build 36)")
                LabeledContent("Engine", value: "Swift 6 + SwiftUI + iOS 26 Liquid Glass")
                LabeledContent("Formats", value: "SillyTavern V2/V3 Cards, Tavo .zip Regexes, World Info")
            }
            Section("Setup") {
                Button("Replay Welcome Onboarding", action: onReplayOnboarding)
            }
        }
        .navigationTitle("About DomChat")
        .navigationBarTitleDisplayMode(.inline)
    }
}
