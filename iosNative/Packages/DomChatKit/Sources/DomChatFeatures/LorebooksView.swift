import SwiftUI
import UniformTypeIdentifiers
import DomChatContracts
import DomChatDesignSystem

public struct LorebooksView: View {
    private let settingsStore: any SettingsStoring
    private let lorebookCodec: any LorebookCodecProtocol
    private let haptics: any HapticPerforming

    @State private var showImporter = false
    @State private var selectedLorebookId: UUID? = nil
    @State private var statusMessage: String? = nil
    @State private var errorMessage: String? = nil

    public init(
        settingsStore: any SettingsStoring,
        lorebookCodec: any LorebookCodecProtocol,
        haptics: any HapticPerforming
    ) {
        self.settingsStore = settingsStore
        self.lorebookCodec = lorebookCodec
        self.haptics = haptics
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
                    haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                    showImporter = true
                } label: {
                    Label("Import Lorebook / World Info (.json)", systemImage: "square.and.arrow.down")
                }

                Button {
                    let book = Lorebook(
                        name: "New Lorebook",
                        description: "Custom worldbuilding lore",
                        entries: [
                            LorebookEntry(name: "Setting Overview", prompt: "Describe key world rules here.", activationType: .always)
                        ]
                    )
                    settingsStore.lorebooks.append(book)
                } label: {
                    Label("Create New Lorebook", systemImage: "plus")
                }
            }

            Section("Installed Lorebooks (\(settingsStore.lorebooks.count))") {
                if settingsStore.lorebooks.isEmpty {
                    Text("Import SillyTavern World Info, Tavern CharacterBook, or DomChat Lorebooks.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(settingsStore.lorebooks) { book in
                        HStack {
                            Button {
                                selectedLorebookId = book.id
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(book.name)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                    Text("\(book.entries.filter(\.enabled).count)/\(book.entries.count) active entries")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { settingsStore.lorebooks.first(where: { $0.id == book.id })?.enabled ?? book.enabled },
                                set: { val in
                                    if let i = settingsStore.lorebooks.firstIndex(where: { $0.id == book.id }) {
                                        settingsStore.lorebooks[i].enabled = val
                                    }
                                }
                            ))
                            .labelsHidden()
                        }
                    }
                    .onDelete { offsets in
                        settingsStore.lorebooks.remove(atOffsets: offsets)
                    }
                }
            }
        }
        .navigationTitle("Lorebooks")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json, .data],
            allowsMultipleSelection: true
        ) { result in
            errorMessage = nil
            statusMessage = nil
            do {
                let urls = try result.get()
                var count = 0
                for url in urls {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: url)
                    let book = try lorebookCodec.parseLorebook(data: data, fileName: url.lastPathComponent)
                    settingsStore.lorebooks.append(book)
                    count += 1
                }
                statusMessage = "Imported \(count) lorebook(s)."
                haptics.perform(.success, enabled: settingsStore.displaySetting.enableUIHaptics)
            } catch {
                errorMessage = error.localizedDescription
                haptics.perform(.error, enabled: settingsStore.displaySetting.enableUIHaptics)
            }
        }
        .sheet(isPresented: Binding(
            get: { selectedLorebookId != nil },
            set: { if !$0 { selectedLorebookId = nil } }
        )) {
            if let bid = selectedLorebookId,
               let fallback = settingsStore.lorebooks.first(where: { $0.id == bid }) {
                LorebookDetailSheet(
                    lorebook: Binding(
                        get: { settingsStore.lorebooks.first(where: { $0.id == bid }) ?? fallback },
                        set: { updated in
                            if let i = settingsStore.lorebooks.firstIndex(where: { $0.id == bid }) {
                                settingsStore.lorebooks[i] = updated
                            }
                        }
                    ),
                    lorebookCodec: lorebookCodec
                )
            }
        }
    }
}

private struct LorebookDetailSheet: View {
    @Binding var lorebook: Lorebook
    let lorebookCodec: any LorebookCodecProtocol
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Info") {
                    TextField("Name", text: $lorebook.name)
                    TextField("Description", text: $lorebook.description, axis: .vertical)
                    Stepper("Token Budget: \(lorebook.tokenBudget)", value: $lorebook.tokenBudget, in: 256...16384, step: 256)
                }
                Section("Entries (\(lorebook.entries.count))") {
                    ForEach(lorebook.entries) { entry in
                        HStack(spacing: 10) {
                            NavigationLink {
                                LorebookEntryEditorView(entry: Binding(
                                    get: { lorebook.entries.first(where: { $0.id == entry.id }) ?? entry },
                                    set: { updated in
                                        if let i = lorebook.entries.firstIndex(where: { $0.id == entry.id }) {
                                            lorebook.entries[i] = updated
                                        }
                                    }
                                ))
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.name.isEmpty ? "Entry" : entry.name)
                                        .font(.subheadline.weight(.medium))
                                    Text(entry.activationType == .always ? "Always Active" : entry.keywords.joined(separator: ", "))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            Toggle("", isOn: Binding(
                                get: { lorebook.entries.first(where: { $0.id == entry.id })?.enabled ?? entry.enabled },
                                set: { val in
                                    if let i = lorebook.entries.firstIndex(where: { $0.id == entry.id }) {
                                        lorebook.entries[i].enabled = val
                                    }
                                }
                            ))
                            .labelsHidden()
                        }
                    }
                    .onDelete { offsets in
                        lorebook.entries.remove(atOffsets: offsets)
                    }

                    Button {
                        lorebook.entries.append(
                            LorebookEntry(name: "New Entry", prompt: "", activationType: .keywords, keywords: ["keyword"])
                        )
                    } label: {
                        Label("Add Entry", systemImage: "plus")
                    }
                }
            }
            .navigationTitle(lorebook.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if let exported = try? lorebookCodec.exportLorebookJSON(lorebook) {
                        ShareLink(item: exported, preview: SharePreview("\(lorebook.name).json")) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct LorebookEntryEditorView: View {
    @Binding var entry: LorebookEntry

    private var primaryKeysText: Binding<String> {
        Binding(
            get: { entry.keywords.joined(separator: ", ") },
            set: { raw in
                entry.keywords = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            }
        )
    }

    private var secondaryKeysText: Binding<String> {
        Binding(
            get: { entry.secondaryKeywords.joined(separator: ", ") },
            set: { raw in
                entry.secondaryKeywords = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            }
        )
    }

    var body: some View {
        Form {
            Section("Entry Info") {
                TextField("Title / Comment", text: $entry.name)
                Toggle("Enabled", isOn: $entry.enabled)
                Picker("Activation", selection: $entry.activationType) {
                    Text("Keywords").tag(LorebookActivationType.keywords)
                    Text("Always Active").tag(LorebookActivationType.always)
                    Text("RAG").tag(LorebookActivationType.rag)
                }
            }

            if entry.activationType != .always {
                Section("Trigger Logic") {
                    TextField("Primary Keywords (comma-separated)", text: primaryKeysText)
                    TextField("Secondary Keywords (comma-separated)", text: secondaryKeysText)
                    Picker("Selective Logic", selection: $entry.selectiveLogic) {
                        ForEach(LorebookSelectiveLogic.allCases, id: \.self) { logic in
                            Text(logic.displayName).tag(logic)
                        }
                    }
                    Toggle("Case Sensitive", isOn: $entry.caseSensitive)
                    Toggle("Match Whole Words", isOn: $entry.matchWholeWords)
                    Toggle("Use Regex", isOn: $entry.useRegex)
                }
            }

            Section("Placement & Priority") {
                Picker("Position", selection: $entry.injectionPosition) {
                    Text("Before System").tag(LorebookInjectionPosition.beforeSystem)
                    Text("After System").tag(LorebookInjectionPosition.afterSystem)
                    Text("In-Chat @ Depth").tag(LorebookInjectionPosition.atDepth)
                }
                if entry.injectionPosition == .atDepth {
                    Stepper("Depth: \(entry.depth)", value: $entry.depth, in: 0...25)
                }
                Stepper("Scan Depth: \(entry.scanDepth)", value: $entry.scanDepth, in: 1...50)
                Stepper("Insertion Order: \(entry.insertionOrder)", value: $entry.insertionOrder, in: 0...1000, step: 10)
                Stepper("Probability: \(entry.probability)%", value: $entry.probability, in: 0...100, step: 5)
            }

            Section("Prompt Text") {
                TextField("Lorebook Content", text: $entry.prompt, axis: .vertical)
                    .lineLimit(5...15)
            }
        }
        .navigationTitle(entry.name.isEmpty ? "Lorebook Entry" : entry.name)
    }
}
