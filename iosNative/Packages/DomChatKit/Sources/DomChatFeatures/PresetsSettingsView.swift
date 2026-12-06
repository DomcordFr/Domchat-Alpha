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

            if let preset = activePreset,
               let presetIdx = settingsStore.chatPresets.firstIndex(where: { $0.id == preset.id }) {
                Section("Active Preset: \(preset.name)") {
                    LabeledContent("Prompt Blocks", value: "\(preset.prompts.filter(\.enabled).count) / \(preset.prompts.count) enabled")
                    LabeledContent("Bundled Regexes", value: "\(preset.regexes.filter(\.enabled).count) / \(preset.regexes.count) enabled")

                    DisclosureGroup("Prompt Blocks (\(preset.prompts.count))") {
                        ForEach(Array(preset.prompts.enumerated()), id: \.element.identifier) { bIdx, block in
                            Toggle(isOn: Binding(
                                get: { settingsStore.chatPresets[presetIdx].prompts[bIdx].enabled },
                                set: { enabled in settingsStore.chatPresets[presetIdx].prompts[bIdx].enabled = enabled }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(block.name)
                                        .font(.subheadline)
                                    Text(block.marker ? "Marker" : block.role.rawValue.capitalized)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }

                    DisclosureGroup("Preset Regex Scripts (\(preset.regexes.count))") {
                        ForEach(Array(preset.regexes.enumerated()), id: \.element.id) { rIdx, rule in
                            Toggle(isOn: Binding(
                                get: { settingsStore.chatPresets[presetIdx].regexes[rIdx].enabled },
                                set: { enabled in settingsStore.chatPresets[presetIdx].regexes[rIdx].enabled = enabled }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(rule.scriptName)
                                        .font(.subheadline)
                                    Text(rule.markdownOnly ? "Display" : (rule.promptOnly ? "Prompt" : "Persist"))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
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
                        settingsStore.chatPresets.removeAll { $0.id == preset.id }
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

                ForEach(Array(settingsStore.globalRegexes.enumerated()), id: \.element.id) { idx, rule in
                    Toggle(isOn: Binding(
                        get: { settingsStore.globalRegexes[idx].enabled },
                        set: { enabled in settingsStore.globalRegexes[idx].enabled = enabled }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rule.scriptName)
                                .font(.subheadline)
                            Text(rule.markdownOnly ? "Display" : (rule.promptOnly ? "Prompt" : "Persist"))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { offsets in
                    settingsStore.globalRegexes.remove(atOffsets: offsets)
                }
            }
        }
        .navigationTitle("Prompt Presets & Regex")
        .navigationBarTitleDisplayMode(.inline)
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
