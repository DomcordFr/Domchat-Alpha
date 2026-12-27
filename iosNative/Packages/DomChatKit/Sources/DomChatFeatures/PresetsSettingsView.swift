import SwiftUI
import UniformTypeIdentifiers
import DomChatContracts
import DomChatDesignSystem

private enum PresetPageTab: String, CaseIterable, Identifiable {
    case prompts = "Prompts"
    case regexes = "Regexes"
    case samplers = "Samplers"
    case export = "Export"
    var id: String { rawValue }
}

public struct PresetsSettingsView: View {
    private let settingsStore: any SettingsStoring
    private let presetCodec: any PresetCodecProtocol
    private let regexCodec: any RegexCodecProtocol
    private let haptics: any HapticPerforming

    @State private var activeTab: PresetPageTab = .prompts
    @State private var showImporter = false
    @State private var importMode: ImportMode = .smartAuto
    @State private var previewPreset: ChatPreset? = nil
    @State private var pendingRegexPack: (label: String, rules: [PresetRegexRule])? = nil
    @State private var errorMessage: String? = nil
    @State private var editingBlockId: String? = nil
    @State private var editingRegexTarget: (isGlobal: Bool, rule: PresetRegexRule)? = nil
    @State private var showRenameDialog = false
    @State private var renameText = ""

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
        DomChatOneUIScaffold(title: "Prompt Presets", bottomChinHeight: 96) {
            VStack(spacing: 14) {
                if let errorMessage {
                    DomChatSettingsGroup {
                        DomChatSettingItem(icon: "exclamationmark.triangle.fill", iconColor: .red, title: errorMessage, showDivider: false)
                    }
                    .padding(.horizontal, 16)
                }

                // Active Preset Card + Manage Row
                DomChatSettingsGroup(title: "Active Preset") {
                    DomChatSettingItem(
                        title: activePreset?.name ?? "Default",
                        subtitle: activePreset == nil ? "Built-in roleplay baseline" : "\(activePreset!.prompts.count) prompts · \(activePreset!.regexes.count) regexes"
                    ) {
                        HStack(spacing: 6) {
                            if activePreset?.isImportedFromST == true {
                                Text("ST").font(.system(size: 9, weight: .bold)).foregroundStyle(.black)
                                    .padding(.horizontal, 6).padding(.vertical, 2).background(Color.white, in: Capsule())
                            }
                            Menu {
                                Button {
                                    settingsStore.updateDisplaySetting { $0.activeChatPresetId = nil }
                                } label: {
                                    HStack {
                                        Text("Default")
                                        if display.activeChatPresetId == nil { Image(systemName: "checkmark") }
                                    }
                                }
                                ForEach(settingsStore.chatPresets) { p in
                                    Button {
                                        settingsStore.updateDisplaySetting { $0.activeChatPresetId = p.id }
                                    } label: {
                                        HStack {
                                            Text(p.name)
                                            if display.activeChatPresetId == p.id { Image(systemName: "checkmark") }
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text("Switch")
                                        .font(.caption.weight(.semibold))
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.system(size: 9, weight: .bold))
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(Color.black, in: Capsule())
                                .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        actionPill("Import", icon: "square.and.arrow.down") {
                            importMode = .smartAuto
                            showImporter = true
                        }
                        actionPill("New", icon: "plus") {
                            createBlankPreset()
                        }
                        if let active = activePreset {
                            Menu {
                                Button("Rename") {
                                    renameText = active.name
                                    showRenameDialog = true
                                }
                                Button("Duplicate") {
                                    var copy = active
                                    copy.id = UUID().uuidString
                                    copy.name = "\(active.name) Copy"
                                    settingsStore.chatPresets.append(copy)
                                    settingsStore.updateDisplaySetting { $0.activeChatPresetId = copy.id }
                                }
                                if let json = try? presetCodec.exportToSillyTavernJSON(preset: active) {
                                    ShareLink(item: json, preview: SharePreview("\(active.name).json")) {
                                        Label("Export ST .json", systemImage: "square.and.arrow.up")
                                    }
                                }
                                Button("Delete Preset", role: .destructive) {
                                    settingsStore.chatPresets.removeAll { $0.id == active.id }
                                    settingsStore.updateDisplaySetting { $0.activeChatPresetId = nil }
                                }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 36, height: 36)
                                    .background(Color.black, in: Circle())
                                    .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                            }
                        }
                    }
                    .padding(12)
                }
                .padding(.horizontal, 16)

                if activePreset == nil {
                    DomChatSettingsGroup(title: "Getting Started") {
                        DomChatSettingItem(
                            icon: "wand.and.stars",
                            iconColor: .white,
                            title: "Create Simple Preset",
                            subtitle: "Initialize editable System, Description & History blocks",
                            action: { createBlankPreset() }
                        )
                        DomChatSettingItem(
                            icon: "doc.zipper",
                            iconColor: .white,
                            title: "Import .json / .zip Pack",
                            subtitle: "Import SillyTavern presets & regex bundles",
                            showDivider: false,
                            action: {
                                importMode = .smartAuto
                                showImporter = true
                            }
                        )
                    }
                    .padding(.horizontal, 16)

                    globalRegexGroup
                } else {
                    // 4-Tab Bar (`Prompts` | `Regexes` | `Samplers` | `Export`)
                    DomChatSegmentedTabs(tabs: PresetPageTab.allCases, selection: $activeTab, height: 40, label: { $0.rawValue })
                        .padding(.horizontal, 16)

                    switch activeTab {
                    case .prompts:
                        promptsTabContent
                    case .regexes:
                        regexesTabContent
                    case .samplers:
                        samplersTabContent
                    case .export:
                        exportTabContent
                    }
                }
            }
            .padding(.bottom, 32)
        }
        .domChatKeyboardDoneToolbar()
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json, .zip, .archive, .data],
            allowsMultipleSelection: true
        ) { result in
            handleImportedFiles(result)
        }
        .sheet(item: $previewPreset) { preset in
            VStack(spacing: 0) {
                DomChatSheetHeader(title: "Import SillyTavern Preset", subtitle: preset.name, onClose: { previewPreset = nil })
                ScrollView {
                    DomChatSettingsGroup {
                        DomChatSettingItem(title: "Name", subtitle: preset.name)
                        DomChatSettingItem(title: "Prompt Blocks", subtitle: "\(preset.prompts.count) (\(preset.prompts.filter(\.enabled).count) enabled)")
                        DomChatSettingItem(title: "Bundled Regex Scripts", subtitle: "\(preset.regexes.count)", showDivider: false)
                    }
                    .padding(16)
                }
                Button("Import & Activate") {
                    settingsStore.chatPresets.append(preset)
                    settingsStore.updateDisplaySetting { $0.activeChatPresetId = preset.id }
                    previewPreset = nil
                    haptics.perform(.success, enabled: display.enableUIHaptics)
                    DomChatToastCenter.shared.show("Activated \"\(preset.name)\"", style: .success)
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 46)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderGradient, lineWidth: 0.7))
                .buttonStyle(.plain)
                .padding(16)
            }
            .background(Color.black.ignoresSafeArea())
        }
        .sheet(isPresented: Binding(
            get: { editingBlockId != nil },
            set: { if !$0 { editingBlockId = nil } }
        )) {
            if let preset = activePreset, let bid = editingBlockId,
               let fallback = preset.prompts.first(where: { $0.identifier == bid }) {
                PresetBlockEditorSheet(
                    block: presetBlockBinding(presetId: preset.id, blockId: bid, fallback: fallback),
                    onClose: { editingBlockId = nil }
                )
            }
        }
        .sheet(isPresented: Binding(
            get: { editingRegexTarget != nil },
            set: { if !$0 { editingRegexTarget = nil } }
        )) {
            if let target = editingRegexTarget {
                let binding: Binding<PresetRegexRule> = target.isGlobal || activePreset == nil
                    ? globalRegexBinding(ruleId: target.rule.id, fallback: target.rule)
                    : presetRegexBinding(presetId: activePreset!.id, ruleId: target.rule.id, fallback: target.rule)
                RegexRuleEditorSheet(rule: binding, regexCodec: regexCodec, onClose: { editingRegexTarget = nil })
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
        }
        .alert("Rename Preset", isPresented: $showRenameDialog) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                if let active = activePreset,
                   let idx = settingsStore.chatPresets.firstIndex(where: { $0.id == active.id }) {
                    settingsStore.chatPresets[idx].name = renameText
                }
            }
        }
    }

    // MARK: - 4 Tabs

    @ViewBuilder
    private var promptsTabContent: some View {
        if let preset = activePreset, let pIdx = settingsStore.chatPresets.firstIndex(where: { $0.id == preset.id }) {
            DomChatSettingsGroup(title: "Prompt Blocks (\(preset.prompts.filter(\.enabled).count)/\(preset.prompts.count))") {
                ForEach(Array(preset.prompts.enumerated()), id: \.element.id) { idx, block in
                    let isRequiredHistory = block.identifier == "chatHistory"
                    DomChatSettingItem(
                        title: block.name,
                        subtitle: block.marker
                            ? (isRequiredHistory ? "Marker · Required" : "Marker")
                            : "\(block.role.rawValue.capitalized) · \(block.injectionPosition == .depth ? "Depth \(block.injectionDepth)" : "In Stack Order")",
                        showDivider: false,
                        action: { editingBlockId = block.identifier }
                    ) {
                        if isRequiredHistory {
                            Text("Core")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white.opacity(0.85))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.black, in: Capsule())
                                .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                        } else {
                            DomChatGlassSwitch(
                                isOn: Binding(
                                    get: { settingsStore.chatPresets[pIdx].prompts[idx].enabled },
                                    set: { settingsStore.chatPresets[pIdx].prompts[idx].enabled = $0 }
                                )
                            )
                        }
                    }
                    .contextMenu {
                        if !isRequiredHistory {
                            Button("Delete Block", systemImage: "trash", role: .destructive) {
                                settingsStore.chatPresets[pIdx].prompts.remove(at: idx)
                            }
                        }
                    }
                }

                Button("+ Add Custom Prompt Block") {
                    let b = PresetPromptBlock(name: "Custom Block", role: .system, content: "")
                    settingsStore.chatPresets[pIdx].prompts.append(b)
                    editingBlockId = b.identifier
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 40)
            }
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder
    private var regexesTabContent: some View {
        VStack(spacing: 14) {
            if let preset = activePreset, let pIdx = settingsStore.chatPresets.firstIndex(where: { $0.id == preset.id }) {
                DomChatSettingsGroup(title: "Preset Regex Scripts (\(preset.regexes.count))") {
                    ForEach(Array(preset.regexes.enumerated()), id: \.element.id) { idx, rule in
                        let stageLabel = (rule.markdownOnly && rule.promptOnly) ? "Both" : (rule.markdownOnly ? "Display Only" : (rule.promptOnly ? "Prompt Only" : "Persist"))
                        DomChatSettingItem(
                            title: rule.scriptName,
                            subtitle: stageLabel,
                            showDivider: idx < preset.regexes.count - 1,
                            action: { editingRegexTarget = (false, rule) }
                        ) {
                            DomChatGlassSwitch(
                                isOn: Binding(
                                    get: { settingsStore.chatPresets[pIdx].regexes[idx].enabled },
                                    set: { settingsStore.chatPresets[pIdx].regexes[idx].enabled = $0 }
                                )
                            )
                        }
                        .contextMenu {
                            Button("Delete Script", systemImage: "trash", role: .destructive) {
                                settingsStore.chatPresets[pIdx].regexes.remove(at: idx)
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        actionPill("Import .json/.zip", icon: "doc.badge.plus") {
                            importMode = .targetPresetRegexes
                            showImporter = true
                        }
                        actionPill("Add Script", icon: "plus") {
                            let r = PresetRegexRule(scriptName: "New Regex Script")
                            settingsStore.chatPresets[pIdx].regexes.append(r)
                            editingRegexTarget = (false, r)
                        }
                    }
                    .padding(12)
                }
                .padding(.horizontal, 16)
            }

            globalRegexGroup
        }
    }

    private var globalRegexGroup: some View {
        DomChatSettingsGroup(title: "Global Regex Scripts (\(settingsStore.globalRegexes.count))") {
            ForEach(Array(settingsStore.globalRegexes.enumerated()), id: \.element.id) { idx, rule in
                let stageLabel = (rule.markdownOnly && rule.promptOnly) ? "Both" : (rule.markdownOnly ? "Display Only" : (rule.promptOnly ? "Prompt Only" : "Persist"))
                DomChatSettingItem(
                    title: rule.scriptName,
                    subtitle: stageLabel,
                    showDivider: idx < settingsStore.globalRegexes.count - 1,
                    action: { editingRegexTarget = (true, rule) }
                ) {
                    DomChatGlassSwitch(
                        isOn: Binding(
                            get: { settingsStore.globalRegexes[idx].enabled },
                            set: { settingsStore.globalRegexes[idx].enabled = $0 }
                        )
                    )
                }
                .contextMenu {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        settingsStore.globalRegexes.remove(at: idx)
                    }
                }
            }
            HStack(spacing: 8) {
                actionPill("Import Global", icon: "doc.badge.plus") {
                    importMode = .globalRegexes
                    showImporter = true
                }
                actionPill("New Global", icon: "plus") {
                    let r = PresetRegexRule(scriptName: "New Global Regex")
                    settingsStore.globalRegexes.append(r)
                    editingRegexTarget = (true, r)
                }
            }
            .padding(12)
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private var samplersTabContent: some View {
        if let preset = activePreset, let pIdx = settingsStore.chatPresets.firstIndex(where: { $0.id == preset.id }) {
            let pBinding = presetBinding(presetId: preset.id, fallback: preset)
            VStack(spacing: 14) {
                DomChatSettingsGroup(title: "Preset Samplers") {
                    DomChatSettingItem(title: "Override Character Samplers") {
                        DomChatGlassSwitch(isOn: pBinding.samplers.enabled)
                    }
                    VStack(spacing: 10) {
                        DomChatSlider(
                            value: Binding(get: { settingsStore.chatPresets[pIdx].samplers.temperature ?? 0.85 }, set: { settingsStore.chatPresets[pIdx].samplers.temperature = $0 }),
                            in: 0...2.0,
                            step: 0.05,
                            label: "Temperature",
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                        DomChatSlider(
                            value: Binding(get: { settingsStore.chatPresets[pIdx].samplers.topP ?? 0.95 }, set: { settingsStore.chatPresets[pIdx].samplers.topP = $0 }),
                            in: 0...1.0,
                            step: 0.05,
                            label: "Top P",
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                        DomChatSlider(
                            value: Binding(get: { Double(settingsStore.chatPresets[pIdx].samplers.topK ?? 40) }, set: { settingsStore.chatPresets[pIdx].samplers.topK = Int($0) }),
                            in: 1...100,
                            step: 1,
                            label: "Top K",
                            display: display,
                            valueFormatter: { "\(Int($0))" }
                        )
                        DomChatSlider(
                            value: Binding(get: { settingsStore.chatPresets[pIdx].samplers.minP ?? 0.0 }, set: { settingsStore.chatPresets[pIdx].samplers.minP = $0 }),
                            in: 0...1.0,
                            step: 0.025,
                            label: "Min P",
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                        DomChatSlider(
                            value: Binding(get: { settingsStore.chatPresets[pIdx].samplers.topA ?? 0.0 }, set: { settingsStore.chatPresets[pIdx].samplers.topA = $0 == 0 ? nil : $0 }),
                            in: 0...1.0,
                            step: 0.025,
                            label: "Top A",
                            display: display,
                            valueFormatter: { $0 == 0 ? "Off" : String(format: "%.2f", $0) }
                        )
                        DomChatSlider(
                            value: Binding(get: { settingsStore.chatPresets[pIdx].samplers.repetitionPenalty ?? 1.0 }, set: { settingsStore.chatPresets[pIdx].samplers.repetitionPenalty = $0 }),
                            in: 1...2.0,
                            step: 0.05,
                            label: "Repetition Penalty",
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                        DomChatSlider(
                            value: Binding(get: { settingsStore.chatPresets[pIdx].samplers.frequencyPenalty ?? 0.0 }, set: { settingsStore.chatPresets[pIdx].samplers.frequencyPenalty = $0 }),
                            in: -2...2.0,
                            step: 0.1,
                            label: "Frequency Penalty",
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                        DomChatSlider(
                            value: Binding(get: { settingsStore.chatPresets[pIdx].samplers.presencePenalty ?? 0.0 }, set: { settingsStore.chatPresets[pIdx].samplers.presencePenalty = $0 }),
                            in: -2...2.0,
                            step: 0.1,
                            label: "Presence Penalty",
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                    }
                    .padding(14)
                }

                DomChatSettingsGroup(title: "Prompt Post-Processing & Prefill") {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("Post-Processing", selection: pBinding.formatting.postProcessing) {
                            ForEach(PromptPostProcessingMode.allCases) { m in Text(m.displayName).tag(m) }
                        }
                        .tint(.white)
                        Toggle("Squash System Messages", isOn: pBinding.formatting.squashSystemMessages)
                            .tint(Color(rgbHex: 0x34C759))
                            .foregroundStyle(.white)
                        TextField("Assistant Prefill", text: pBinding.formatting.assistantPrefill, axis: .vertical)
                            .lineLimit(2...5)
                            .padding(10)
                            .foregroundStyle(.white)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                    }
                    .padding(14)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder
    private var exportTabContent: some View {
        if let preset = activePreset {
            VStack(spacing: 14) {
                DomChatSettingsGroup(title: "Preset Summary") {
                    DomChatSettingItem(title: "Preset Name", subtitle: preset.name)
                    DomChatSettingItem(title: "Prompt Blocks", subtitle: "\(preset.prompts.count) total · \(preset.prompts.filter(\.enabled).count) enabled")
                    DomChatSettingItem(title: "Regex Scripts", subtitle: "\(preset.regexes.count) bundled")
                    DomChatSettingItem(title: "Post-Processing", subtitle: preset.formatting.postProcessing.displayName)
                    DomChatSettingItem(title: "Max Response Tokens", subtitle: "\(preset.samplers.maxResponseTokens ?? 4096)", showDivider: false)
                }

                if let exported = try? presetCodec.exportToSillyTavernJSON(preset: preset) {
                    ShareLink(item: exported, preview: SharePreview("\(preset.name).json")) {
                        Text("Export SillyTavern JSON")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity).frame(height: 46)
                            .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                    }
                }

                Button("Delete Preset", role: .destructive) {
                    settingsStore.chatPresets.removeAll { $0.id == preset.id }
                    settingsStore.updateDisplaySetting { $0.activeChatPresetId = nil }
                    haptics.perform(.thud, enabled: display.enableUIHaptics)
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 46)
                .background(Color(rgbHex: 0xE53935), in: Capsule())
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Helpers

    private func actionPill(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.caption2)
                Text(title).font(.caption.weight(.bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(Color.white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func createBlankPreset() {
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
                var foundPreset: ChatPreset? = nil
                var presetSourceIndex: Int? = nil
                for (idx, item) in loaded.enumerated() where !regexCodec.isZipPayload(item.data, fileName: item.name) {
                    if let raw = String(data: item.data, encoding: .utf8),
                       let parsedPreset = try? presetCodec.parseSillyTavernPreset(rawJSON: raw, fileName: item.name) {
                        foundPreset = parsedPreset
                        presetSourceIndex = idx
                        break
                    }
                }
                if var preset = foundPreset {
                    let remaining = loaded.enumerated().filter { $0.offset != presetSourceIndex }.map(\.element)
                    if !remaining.isEmpty, let coRegexes = try? regexCodec.parseRegexes(from: remaining), !coRegexes.isEmpty {
                        let merged = regexCodec.mergeRegexRules(existing: preset.regexes, incoming: coRegexes)
                        preset.regexes = merged.merged
                    }
                    previewPreset = preset
                    return
                }
            }

            let parsedRules = try regexCodec.parseRegexes(from: loaded)
            switch importMode {
            case .globalRegexes: applyGlobalRegexes(parsedRules)
            case .targetPresetRegexes:
                if let active = activePreset { applyRegexesToPreset(presetId: active.id, rules: parsedRules) }
                else { applyGlobalRegexes(parsedRules) }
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
        haptics.perform(.success, enabled: display.enableUIHaptics)
        DomChatToastCenter.shared.show("Global regexes: +\(merge.addedCount) added, \(merge.updatedCount) updated", style: .success)
    }

    private func applyRegexesToPreset(presetId: String, rules: [PresetRegexRule]) {
        guard let idx = settingsStore.chatPresets.firstIndex(where: { $0.id == presetId }) else { return }
        let merge = regexCodec.mergeRegexRules(existing: settingsStore.chatPresets[idx].regexes, incoming: rules)
        settingsStore.chatPresets[idx].regexes = merge.merged
        haptics.perform(.success, enabled: display.enableUIHaptics)
        DomChatToastCenter.shared.show("Preset regexes: +\(merge.addedCount) added, \(merge.updatedCount) updated", style: .success)
    }
}

// MARK: - Block Editor & 4-Scope Regex Rule Editor Sheets

private struct PresetBlockEditorSheet: View {
    @Binding var block: PresetPromptBlock
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: block.name, subtitle: block.marker ? "Marker Block" : "Custom Prompt Block", onClose: onClose)
            ScrollView {
                VStack(spacing: 14) {
                    DomChatSettingsGroup {
                        DomChatSettingItem(title: "Include in prompt") {
                            DomChatGlassSwitch(isOn: $block.enabled)
                        }
                        if !block.marker {
                            VStack(spacing: 10) {
                                TextField("Block Name", text: $block.name)
                                    .padding(10).foregroundStyle(.white)
                                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                                DomChatSegmentedTabs(
                                    tabs: [PresetBlockRole.system, .user, .assistant],
                                    selection: $block.role,
                                    height: 36,
                                    label: { role in
                                        switch role {
                                        case .system: "System"
                                        case .user: "User"
                                        case .assistant: "Assistant"
                                        }
                                    }
                                )
                                DomChatSegmentedTabs(
                                    tabs: [PresetBlockPosition.relative, .depth],
                                    selection: $block.injectionPosition,
                                    height: 36,
                                    label: { pos in
                                        switch pos {
                                        case .relative: "In Stack Order"
                                        case .depth: "In-Chat @ Depth"
                                        }
                                    }
                                )
                                if block.injectionPosition == .depth {
                                    Stepper("Depth: \(block.injectionDepth)", value: $block.injectionDepth, in: 0...25)
                                        .foregroundStyle(.white)
                                }
                                TextField("Prompt Content (supports {{char}}, {{user}})", text: $block.content, axis: .vertical)
                                    .lineLimit(6...18)
                                    .font(.caption.monospaced())
                                    .padding(10)
                                    .foregroundStyle(.white)
                                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            }
                            .padding(14)
                        }
                    }
                }
                .padding(16)
            }
            Button("Done", action: onClose)
                .font(.subheadline.weight(.bold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 46)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                .buttonStyle(.plain)
                .padding(16)
        }
        .background(Color.black.ignoresSafeArea())
        .domChatKeyboardDoneToolbar()
    }
}

private struct RegexRuleEditorSheet: View {
    @Binding var rule: PresetRegexRule
    let regexCodec: any RegexCodecProtocol
    let onClose: () -> Void
    @State private var testInput: String = "<think>example reasoning</think>\nHello *world*!"

    private let scopes: [(name: String, placementId: Int)] = [
        ("AI Output", 2),
        ("User Input", 1),
        ("World Info", 3),
        ("Reasoning", 4),
    ]

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: rule.scriptName, subtitle: "Regex Script Editor", onClose: onClose)
            ScrollView {
                VStack(spacing: 14) {
                    DomChatSettingsGroup(title: "Script Details") {
                        DomChatSettingItem(title: "Enabled") { DomChatGlassSwitch(isOn: $rule.enabled) }
                        DomChatSettingItem(title: "Display Only") { DomChatGlassSwitch(isOn: $rule.markdownOnly) }
                        DomChatSettingItem(title: "Prompt Only") { DomChatGlassSwitch(isOn: $rule.promptOnly) }
                        DomChatSettingItem(title: "Run on Edit", showDivider: false) { DomChatGlassSwitch(isOn: $rule.runOnEdit) }
                    }

                    // 4 Scope Pills (`AI Output`, `User Input`, `World Info`, `Reasoning`, NO Slash Command)
                    DomChatSettingsGroup(title: "Applies To") {
                        HStack(spacing: 6) {
                            ForEach(scopes, id: \.placementId) { s in
                                let active = rule.placement.contains(s.placementId)
                                Button(s.name) {
                                    if active { rule.placement.removeAll { $0 == s.placementId } }
                                    else { rule.placement.append(s.placementId) }
                                }
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(active ? .black : .white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(active ? Color.white : Color.white.opacity(0.08), in: Capsule())
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(14)
                    }

                    DomChatSettingsGroup(title: "Pattern & Replace") {
                        VStack(spacing: 10) {
                            TextField("Script Name", text: $rule.scriptName)
                                .padding(10).foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            TextField("Find Regex (/pattern/flags)", text: $rule.findRegex)
                                .font(.caption.monospaced())
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .padding(10).foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            if !rule.findRegex.isEmpty && (try? NSRegularExpression(pattern: rule.findRegex.trimmingCharacters(in: CharacterSet(charactersIn: "/")))) == nil {
                                HStack(spacing: 4) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                    Text("Invalid regular expression syntax")
                                }
                                .font(.caption2)
                                .foregroundStyle(Color(rgbHex: 0xFF6B6B))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            TextField("Replace With", text: $rule.replaceString, axis: .vertical)
                                .font(.caption.monospaced())
                                .lineLimit(2...6)
                                .padding(10).foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            HStack(spacing: 12) {
                                Stepper("Min Depth: \(rule.minDepth ?? 0)", value: Binding(
                                    get: { rule.minDepth ?? 0 },
                                    set: { rule.minDepth = $0 == 0 ? nil : $0 }
                                ), in: 0...999)
                                .font(.caption)
                                .foregroundStyle(.white)
                            }
                            HStack(spacing: 12) {
                                Stepper("Max Depth: \(rule.maxDepth.map(String.init) ?? "∞")", value: Binding(
                                    get: { rule.maxDepth ?? 0 },
                                    set: { rule.maxDepth = $0 == 0 ? nil : $0 }
                                ), in: 0...999)
                                .font(.caption)
                                .foregroundStyle(.white)
                            }
                            Toggle("Substitute Macros in Pattern", isOn: Binding(
                                get: { rule.substituteRegex != 0 },
                                set: { rule.substituteRegex = $0 ? 1 : 0 }
                            ))
                            .font(.caption)
                            .foregroundStyle(.white)
                            .tint(Color(rgbHex: 0x34C759))
                            TextField("Trim Out Strings (comma-separated)", text: Binding(
                                get: { rule.trimStrings.joined(separator: ", ") },
                                set: { rule.trimStrings = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
                            ))
                            .font(.caption.monospaced())
                            .padding(10).foregroundStyle(.white)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                        }
                        .padding(14)
                    }

                    DomChatSettingsGroup(title: "Live Tester") {
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Sample text...", text: $testInput, axis: .vertical)
                                .lineLimit(2...4)
                                .padding(10).foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            let stage: RegexApplyStage = rule.markdownOnly ? .display : (rule.promptOnly ? .prompt : .persist)
                            let output = regexCodec.applyRegexRules(text: testInput, rules: [rule], placement: rule.placement.first ?? 2, stage: stage, depth: 0, charName: "Vexa", userName: "User")
                            Text(output.isEmpty ? "(empty output)" : output)
                                .font(.caption.monospaced())
                                .foregroundStyle(.white.opacity(0.75))
                        }
                        .padding(14)
                    }
                }
                .padding(16)
            }
            Button("Save", action: onClose)
                .font(.subheadline.weight(.bold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 46)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                .buttonStyle(.plain)
                .padding(16)
        }
        .background(Color.black.ignoresSafeArea())
        .domChatKeyboardDoneToolbar()
    }
}
