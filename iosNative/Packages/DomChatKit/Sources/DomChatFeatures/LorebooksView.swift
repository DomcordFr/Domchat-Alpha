import SwiftUI
import UniformTypeIdentifiers
import DomChatContracts
import DomChatDesignSystem

public struct LorebooksView: View {
    private let settingsStore: any SettingsStoring
    private let lorebookCodec: any LorebookCodecProtocol
    private let haptics: any HapticPerforming

    @State private var showImporter = false
    @State private var selectedLorebookIndex: Int? = nil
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
                    ForEach(Array(settingsStore.lorebooks.enumerated()), id: \.element.id) { idx, book in
                        HStack {
                            Button {
                                selectedLorebookIndex = idx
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
                                get: { settingsStore.lorebooks[idx].enabled },
                                set: { settingsStore.lorebooks[idx].enabled = $0 }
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
            get: { selectedLorebookIndex != nil },
            set: { if !$0 { selectedLorebookIndex = nil } }
        )) {
            if let idx = selectedLorebookIndex, idx < settingsStore.lorebooks.count {
                LorebookDetailSheet(
                    lorebook: Binding(
                        get: { settingsStore.lorebooks[idx] },
                        set: { settingsStore.lorebooks[idx] = $0 }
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
                }
                Section("Entries (\(lorebook.entries.count))") {
                    ForEach(Array(lorebook.entries.enumerated()), id: \.element.id) { idx, entry in
                        Toggle(isOn: Binding(
                            get: { lorebook.entries[idx].enabled },
                            set: { lorebook.entries[idx].enabled = $0 }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.name)
                                    .font(.subheadline.weight(.medium))
                                Text(entry.activationType == .always ? "Always Active" : entry.keywords.joined(separator: ", "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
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
