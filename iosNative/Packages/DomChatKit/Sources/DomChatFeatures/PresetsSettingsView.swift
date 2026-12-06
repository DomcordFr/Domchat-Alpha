import SwiftUI
import UniformTypeIdentifiers
import DomChatContracts
import DomChatDesignSystem

public struct PresetsSettingsView: View {
    private let settingsStore: any SettingsStoring
    private let presetCodec: any PresetCodecProtocol
    private let regexCodec: any RegexCodecProtocol
    private let haptics: any HapticPerforming

    @State private var showImporter = false
    @State private var importMode: ImportMode = .smartAuto
    @State private var previewPreset: ChatPreset? = nil
    @State private var pendingRegexPack: (label: String, rules: [PresetRegexRule])? = nil
    @State private var statusMessage: String? = nil
    @State private var errorMessage: String? = nil
    @State private var showSamplerSheet = false

    private enum ImportMode {
        case smartAuto
        case globalRegexes
        case targetPresetRegexes
    }

    public init(
        settingsStore: any SettingsStoring,
        presetCodec: any PresetCodecProtocol,
        regexCodec: any RegexCodecProtocol,
        haptics: any HapticPerforming
    ) {
        self.settingsStore = settingsStore
        self.presetCodec = presetCodec
        self.regexCodec = regexCodec
        self.haptics = haptics
    }

    private var display: DisplaySetting { settingsStore.displaySetting }
    private var activePreset: ChatPreset? {
        guard let id = display.activeChatPresetId else { return nil }
        return settingsStore.chatPresets.first(where: { $0.id == id })
    }

    public var body: some View {
        List {
            if let statusMessage {
                Section {
                    Label(statusMessage, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }
            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }

            Section {
                Button {
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    importMode = .smartAuto
                    showImporter = true
                } label: {
                    Label("Import Preset (.json) or Tavo Pack (.zip)", systemImage: "square.and.arrow.down")
                }

                Button {
                    let custom = ChatPreset(
                        name: "Custom RP Preset",
                        prompts: [
                            PresetPromptBlock(identifier: "main", name: "Main System Prompt", role: .system, content: "Stay in character at all times.", systemPrompt: true),
                            PresetPromptBlock(identifier: "charDescription", name: "Character Description", marker: true, systemPrompt: true),
                            PresetPromptBlock(identifier: "chatHistory", name: "Chat History", marker: true, systemPrompt: true),
                        ]
                    )
                    settingsStore.chatPresets.append(custom)
                    settingsStore.updateDisplaySetting { $0.activeChatPresetId = custom.id }
                } label: {
                    Label("Create Blank Preset", systemImage: "plus")
                }

                if !settingsStore.chatPresets.isEmpty {
                    Picker("Active Preset", selection: Binding(
                        get: { display.activeChatPresetId ?? "" },
                        set: { newId in
                            settingsStore.updateDisplaySetting {
                                $0.activeChatPresetId = newId.isEmpty ? nil : newId
                            }
                        }
                    )) {
                        Text("Built-in Default").tag("")
                        ForEach(settingsStore.chatPresets) { preset in
                            Text(preset.name).tag(preset.id)
                        }
                    }
                }
            } header: {
                Text("Chat Completion Presets")
            } footer: {
                Text("Presets with bundled regex scripts (like Vexa or Sola) auto-import their regexes. Tavo .zip archives and multi-file JSON packs are deduplicated automatically.")
            }

            if let preset = activePreset {
                let presetId = preset.id
                Section("Active Preset: \(preset.name)") {
                    Button {
                        showSamplerSheet = true
                    } label: {
                        Label("Samplers, Prefill & Post-Processing", systemImage: "dial.medium")
                    }

                    DisclosureGroup("Prompt Blocks (\(preset.prompts.filter(\.enabled).count)/\(preset.prompts.count))") {
                        ForEach(preset.prompts) { block in
                            HStack(spacing: 10) {
                                NavigationLink {
                                    PresetBlockEditorView(block: presetBlockBinding(presetId: presetId, blockId: block.identifier, fallback: block))
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(block.name)
                                            .font(.subheadline)
                                            .foregroundStyle(.primary)
                                        Text(block.marker ? "Marker" : "\(block.role.rawValue.capitalized) · \(block.injectionPosition == .depth ? "Depth \(block.injectionDepth)" : "Relative")")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Toggle("", isOn: Binding(
                                    get: {
                                        settingsStore.chatPresets.first(where: { $0.id == presetId })?.prompts.first(where: { $0.identifier == block.identifier })?.enabled ?? block.enabled
                                    },
                                    set: { val in
                                        if let pIdx = settingsStore.chatPresets.firstIndex(where: { $0.id == presetId }),
                                           let bIdx = settingsStore.chatPresets[pIdx].prompts.firstIndex(where: { $0.identifier == block.identifier }) {
                                            settingsStore.chatPresets[pIdx].prompts[bIdx].enabled = val
                                        }
                                    }
                                ))
                                .labelsHidden()
                            }
                        }
                        .onMove { from, to in
                            if let pIdx = settingsStore.chatPresets.firstIndex(where: { $0.id == presetId }) {
                                settingsStore.chatPresets[pIdx].prompts.move(fromOffsets: from, toOffset: to)
                            }
                        }
                        .onDelete { offsets in
                            if let pIdx = settingsStore.chatPresets.firstIndex(where: { $0.id == presetId }) {
                                settingsStore.chatPresets[pIdx].prompts.remove(atOffsets: offsets)
                            }
                        }

                        Button {
                            if let pIdx = settingsStore.chatPresets.firstIndex(where: { $0.id == presetId }) {
                                settingsStore.chatPresets[pIdx].prompts.append(
                                    PresetPromptBlock(name: "Custom Block", role: .system, content: "")
                                )
                            }
                        } label: {
                            Label("Add Prompt Block", systemImage: "plus")
                        }
                    }

                    DisclosureGroup("Preset Regex Scripts (\(preset.regexes.count))") {
                        ForEach(preset.regexes) { rule in
                            HStack(spacing: 10) {
                                NavigationLink {
                                    RegexScriptEditorView(
                                        rule: presetRegexBinding(presetId: presetId, ruleId: rule.id, fallback: rule),
                                        regexCodec: regexCodec
                                    )
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(rule.scriptName)
                                            .font(.subheadline)
                                            .foregroundStyle(.primary)
                                        Text(rule.markdownOnly ? "Display" : (rule.promptOnly ? "Prompt" : "Persist"))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Toggle("", isOn: Binding(
                                    get: {
                                        settingsStore.chatPresets.first(where: { $0.id == presetId })?.regexes.first(where: { $0.id == rule.id })?.enabled ?? rule.enabled
                                    },
                                    set: { val in
                                        if let pIdx = settingsStore.chatPresets.firstIndex(where: { $0.id == presetId }),
                                           let rIdx = settingsStore.chatPresets[pIdx].regexes.firstIndex(where: { $0.id == rule.id }) {
                                            settingsStore.chatPresets[pIdx].regexes[rIdx].enabled = val
                                        }
                                    }
                                ))
                                .labelsHidden()
                            }
                        }
                        .onDelete { offsets in
                            if let pIdx = settingsStore.chatPresets.firstIndex(where: { $0.id == presetId }) {
                                settingsStore.chatPresets[pIdx].regexes.remove(atOffsets: offsets)
                            }
                        }
                    }

                    Button {
                        haptics.perform(.pop, enabled: display.enableUIHaptics)
                        importMode = .targetPresetRegexes
                        showImporter = true
                    } label: {
                        Label("Import Regex (.json / .zip) to Preset", systemImage: "doc.badge.plus")
                    }

                    if let exported = try? presetCodec.exportToSillyTavernJSON(preset: preset) {
                        ShareLink(item: exported, preview: SharePreview("\(preset.name).json")) {
                            Label("Export Preset JSON", systemImage: "square.and.arrow.up")
                        }
                    }

                    Button(role: .destructive) {
                        settingsStore.chatPresets.removeAll { $0.id == presetId }
                        settingsStore.updateDisplaySetting { $0.activeChatPresetId = nil }
                    } label: {
                        Label("Delete Preset", systemImage: "trash")
                    }
                }
            }

            Section("Global Regex Scripts (\(settingsStore.globalRegexes.count))") {
                Button {
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    importMode = .globalRegexes
                    showImporter = true
                } label: {
                    Label("Import Global Regex (.json / .zip)", systemImage: "plus.circle")
                }

                Button {
                    settingsStore.globalRegexes.append(PresetRegexRule(scriptName: "New Regex Script", findRegex: "", replaceString: ""))
                } label: {
                    Label("Create New Global Regex", systemImage: "plus")
                }

                ForEach(settingsStore.globalRegexes) { rule in
                    HStack(spacing: 10) {
                        NavigationLink {
                            RegexScriptEditorView(
                                rule: globalRegexBinding(ruleId: rule.id, fallback: rule),
                                regexCodec: regexCodec
                            )
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rule.scriptName)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                Text(rule.markdownOnly ? "Display" : (rule.promptOnly ? "Prompt" : "Persist"))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Toggle("", isOn: Binding(
                            get: { settingsStore.globalRegexes.first(where: { $0.id == rule.id })?.enabled ?? rule.enabled },
                            set: { val in
                                if let i = settingsStore.globalRegexes.firstIndex(where: { $0.id == rule.id }) {
                                    settingsStore.globalRegexes[i].enabled = val
                                }
                            }
                        ))
                        .labelsHidden()
                    }
                }
                .onDelete { offsets in
                    settingsStore.globalRegexes.remove(atOffsets: offsets)
                }
            }
        }
        .navigationTitle("Prompt Presets & Regex")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showSamplerSheet) {
            if let preset = activePreset {
                PresetSamplersAndFormattingSheet(
                    preset: presetBinding(presetId: preset.id, fallback: preset),
                    display: display
                )
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json, .zip, .archive, .data],
            allowsMultipleSelection: true
        ) { result in
            handleImportedFiles(result)
        }
        .sheet(item: $previewPreset) { preset in
            NavigationStack {
                Form {
                    Section("Preset Summary") {
                        LabeledContent("Name", value: preset.name)
                        LabeledContent("Prompt Blocks", value: "\(preset.prompts.count) (\(preset.prompts.filter(\.enabled).count) enabled)")
                        LabeledContent("Bundled Regex Scripts", value: "\(preset.regexes.count)")
                    }
                }
                .navigationTitle("Import SillyTavern Preset")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { previewPreset = nil }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Import & Activate") {
                            settingsStore.chatPresets.append(preset)
                            settingsStore.updateDisplaySetting { $0.activeChatPresetId = preset.id }
                            statusMessage = "Imported \"\(preset.name)\" with \(preset.regexes.count) regex script(s)."
                            previewPreset = nil
                            haptics.perform(.success, enabled: display.enableUIHaptics)
                        }
                    }
                }
            }
        }
        .confirmationDialog(
            "Import Regex Scripts",
            isPresented: Binding(
                get: { pendingRegexPack != nil },
                set: { if !$0 { pendingRegexPack = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let pack = pendingRegexPack {
                if let preset = activePreset {
                    Button("Add / Update in \"\(preset.name)\"") {
                        applyRegexesToPreset(presetId: preset.id, rules: pack.rules)
                        pendingRegexPack = nil
                    }
                }
                Button("Import as Global Regexes") {
                    applyGlobalRegexes(pack.rules)
                    pendingRegexPack = nil
                }
                Button("Cancel", role: .cancel) { pendingRegexPack = nil }
            }
        } message: {
            if let pack = pendingRegexPack {
                Text("Detected \(pack.rules.count) regex script(s) from \(pack.label).")
            }
        }
    }

    private func presetBinding(presetId: String, fallback: ChatPreset) -> Binding<ChatPreset> {
        Binding(
            get: { settingsStore.chatPresets.first(where: { $0.id == presetId }) ?? fallback },
            set: { updated in
                if let i = settingsStore.chatPresets.firstIndex(where: { $0.id == presetId }) {
                    settingsStore.chatPresets[i] = updated
                }
            }
        )
    }

    private func presetBlockBinding(presetId: String, blockId: String, fallback: PresetPromptBlock) -> Binding<PresetPromptBlock> {
        Binding(
            get: { settingsStore.chatPresets.first(where: { $0.id == presetId })?.prompts.first(where: { $0.identifier == blockId }) ?? fallback },
            set: { updated in
                if let pi = settingsStore.chatPresets.firstIndex(where: { $0.id == presetId }),
                   let bi = settingsStore.chatPresets[pi].prompts.firstIndex(where: { $0.identifier == blockId }) {
                    settingsStore.chatPresets[pi].prompts[bi] = updated
                }
            }
        )
    }

    private func presetRegexBinding(presetId: String, ruleId: String, fallback: PresetRegexRule) -> Binding<PresetRegexRule> {
        Binding(
            get: { settingsStore.chatPresets.first(where: { $0.id == presetId })?.regexes.first(where: { $0.id == ruleId }) ?? fallback },
            set: { updated in
                if let pi = settingsStore.chatPresets.firstIndex(where: { $0.id == presetId }),
                   let ri = settingsStore.chatPresets[pi].regexes.firstIndex(where: { $0.id == ruleId }) {
                    settingsStore.chatPresets[pi].regexes[ri] = updated
                }
            }
        )
    }

    private func globalRegexBinding(ruleId: String, fallback: PresetRegexRule) -> Binding<PresetRegexRule> {
        Binding(
            get: { settingsStore.globalRegexes.first(where: { $0.id == ruleId }) ?? fallback },
            set: { updated in
                if let i = settingsStore.globalRegexes.firstIndex(where: { $0.id == ruleId }) {
                    settingsStore.globalRegexes[i] = updated
                }
            }
        )
    }

    private func handleImportedFiles(_ result: Result<[URL], Error>) {
        errorMessage = nil
        statusMessage = nil
        do {
            let urls = try result.get()
            var loaded: [(name: String?, data: Data)] = []
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                loaded.append((url.lastPathComponent, data))
            }

            if importMode == .smartAuto {
                for (name, data) in loaded where !regexCodec.isZipPayload(data, fileName: name) {
                    if let raw = String(data: data, encoding: .utf8),
                       let parsedPreset = try? presetCodec.parseSillyTavernPreset(rawJSON: raw, fileName: name) {
                        previewPreset = parsedPreset
                        return
                    }
                }
            }

            let parsedRules = try regexCodec.parseRegexes(from: loaded)
            switch importMode {
            case .globalRegexes:
                applyGlobalRegexes(parsedRules)
            case .targetPresetRegexes:
                if let active = activePreset {
                    applyRegexesToPreset(presetId: active.id, rules: parsedRules)
                } else {
                    applyGlobalRegexes(parsedRules)
                }
            case .smartAuto:
                if activePreset != nil {
                    let label = loaded.count == 1 ? (loaded.first?.name ?? "pack") : "\(loaded.count) files"
                    pendingRegexPack = (label, parsedRules)
                } else {
                    applyGlobalRegexes(parsedRules)
                }
            }
        } catch {
            errorMessage = error.localizedDescription
            haptics.perform(.error, enabled: display.enableUIHaptics)
        }
    }

    private func applyGlobalRegexes(_ rules: [PresetRegexRule]) {
        let merge = regexCodec.mergeRegexRules(existing: settingsStore.globalRegexes, incoming: rules)
        settingsStore.globalRegexes = merge.merged
        statusMessage = "Global regexes: +\(merge.addedCount) added, \(merge.updatedCount) updated."
        haptics.perform(.success, enabled: display.enableUIHaptics)
    }

    private func applyRegexesToPreset(presetId: String, rules: [PresetRegexRule]) {
        guard let idx = settingsStore.chatPresets.firstIndex(where: { $0.id == presetId }) else { return }
        let merge = regexCodec.mergeRegexRules(existing: settingsStore.chatPresets[idx].regexes, incoming: rules)
        settingsStore.chatPresets[idx].regexes = merge.merged
        statusMessage = "Preset regexes: +\(merge.addedCount) added, \(merge.updatedCount) updated."
        haptics.perform(.success, enabled: display.enableUIHaptics)
    }
}

private struct PresetBlockEditorView: View {
    @Binding var block: PresetPromptBlock

    var body: some View {
        Form {
            Section("Block Info") {
                TextField("Name", text: $block.name)
                Toggle("Enabled", isOn: $block.enabled)
                if !block.marker {
                    Picker("Role", selection: $block.role) {
                        Text("System").tag(PresetBlockRole.system)
                        Text("User").tag(PresetBlockRole.user)
                        Text("Assistant").tag(PresetBlockRole.assistant)
                    }
                    Picker("Position", selection: $block.injectionPosition) {
                        Text("Relative Order").tag(PresetBlockPosition.relative)
                        Text("In-Chat @ Depth").tag(PresetBlockPosition.depth)
                    }
                    if block.injectionPosition == .depth {
                        Stepper("Depth: \(block.injectionDepth)", value: $block.injectionDepth, in: 0...25)
                    }
                }
            }
            if !block.marker {
                Section("Prompt Content") {
                    TextField("Content", text: $block.content, axis: .vertical)
                        .lineLimit(6...18)
                        .font(.subheadline.monospaced())
                }
            }
        }
        .navigationTitle(block.name)
    }
}

private struct PresetSamplersAndFormattingSheet: View {
    @Binding var preset: ChatPreset
    let display: DisplaySetting
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Core Samplers") {
                    Toggle("Enable Preset Samplers", isOn: $preset.samplers.enabled)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(String(format: "Temperature (%.2f)", preset.samplers.temperature ?? 0.85))
                        DomChatSlider(
                            value: Binding(get: { preset.samplers.temperature ?? 0.85 }, set: { preset.samplers.temperature = $0 }),
                            in: 0...2.0,
                            step: 0.05,
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(String(format: "Top P (%.2f)", preset.samplers.topP ?? 0.95))
                        DomChatSlider(
                            value: Binding(get: { preset.samplers.topP ?? 0.95 }, set: { preset.samplers.topP = $0 }),
                            in: 0.05...1.0,
                            step: 0.05,
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                    }
                    Stepper("Top K: \(preset.samplers.topK ?? 0)", value: Binding(get: { preset.samplers.topK ?? 0 }, set: { preset.samplers.topK = $0 == 0 ? nil : $0 }), in: 0...200)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(String(format: "Frequency Penalty (%.2f)", preset.samplers.frequencyPenalty ?? 0))
                        DomChatSlider(
                            value: Binding(get: { preset.samplers.frequencyPenalty ?? 0 }, set: { preset.samplers.frequencyPenalty = $0 }),
                            in: -2.0...2.0,
                            step: 0.1,
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(String(format: "Presence Penalty (%.2f)", preset.samplers.presencePenalty ?? 0))
                        DomChatSlider(
                            value: Binding(get: { preset.samplers.presencePenalty ?? 0 }, set: { preset.samplers.presencePenalty = $0 }),
                            in: -2.0...2.0,
                            step: 0.1,
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                    }
                    Stepper(
                        "Max Response Tokens: \(preset.samplers.maxResponseTokens ?? 4096)",
                        value: Binding(get: { preset.samplers.maxResponseTokens ?? 4096 }, set: { preset.samplers.maxResponseTokens = $0 }),
                        in: 256...32768,
                        step: 256
                    )
                    Stepper(
                        "Max Context Tokens: \(preset.samplers.maxContextTokens ?? 131072)",
                        value: Binding(get: { preset.samplers.maxContextTokens ?? 131072 }, set: { preset.samplers.maxContextTokens = $0 }),
                        in: 4096...262144,
                        step: 4096
                    )
                }

                Section("Formatting & Post-Processing") {
                    Picker("Post-Processing", selection: $preset.formatting.postProcessing) {
                        ForEach(PromptPostProcessingMode.allCases) { m in
                            Text(m.displayName).tag(m)
                        }
                    }
                    Toggle("Squash System Messages", isOn: $preset.formatting.squashSystemMessages)
                    TextField("World Info Format", text: $preset.formatting.wiFormat)
                    TextField("Personality Format", text: $preset.formatting.personalityFormat)
                    TextField("Scenario Format", text: $preset.formatting.scenarioFormat, axis: .vertical)
                    TextField("Assistant Prefill", text: $preset.formatting.assistantPrefill, axis: .vertical)
                        .lineLimit(2...5)
                }
            }
            .navigationTitle("Samplers & Formatting")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

private struct RegexScriptEditorView: View {
    @Binding var rule: PresetRegexRule
    let regexCodec: any RegexCodecProtocol
    @State private var testInput: String = "<think>example reasoning</think>\nHello *world*!"

    var body: some View {
        Form {
            Section("Rule Details") {
                TextField("Script Name", text: $rule.scriptName)
                Toggle("Enabled", isOn: $rule.enabled)
                Toggle("Display Only (markdownOnly)", isOn: $rule.markdownOnly)
                Toggle("Prompt Only (promptOnly)", isOn: $rule.promptOnly)
                Toggle("Run On Edit", isOn: $rule.runOnEdit)
            }
            Section("Pattern & Replacement") {
                TextField("Find Regex (/pattern/flags)", text: $rule.findRegex)
                    .font(.subheadline.monospaced())
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                TextField("Replace String", text: $rule.replaceString, axis: .vertical)
                    .font(.subheadline.monospaced())
                    .lineLimit(2...6)
            }
            Section("Live Tester") {
                TextField("Sample input...", text: $testInput, axis: .vertical)
                    .lineLimit(2...5)
                let stage: RegexApplyStage = rule.markdownOnly ? .display : (rule.promptOnly ? .prompt : .persist)
                let output = regexCodec.applyRegexRules(
                    text: testInput,
                    rules: [rule],
                    placement: rule.placement.first ?? 2,
                    stage: stage,
                    depth: 0,
                    charName: "Vexa",
                    userName: "User"
                )
                Text(output.isEmpty ? "(empty output)" : output)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(rule.scriptName)
    }
}
