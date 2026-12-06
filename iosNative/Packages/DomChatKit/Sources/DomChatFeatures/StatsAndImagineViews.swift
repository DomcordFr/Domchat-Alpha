import SwiftUI
import UIKit
import UniformTypeIdentifiers
import DomChatContracts
import DomChatDesignSystem

// MARK: - Stats & Activity Heatmap Dashboard

public struct StatsDashboardView: View {
    private let statsProvider: any StatsProviding
    private let display: DisplaySetting

    @State private var summary = StatsSummary()

    public init(statsProvider: any StatsProviding, display: DisplaySetting) {
        self.statsProvider = statsProvider
        self.display = display
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    statCard(title: "Conversations", value: "\(summary.totalConversations)", icon: "bubble.left.and.bubble.right.fill")
                    statCard(title: "Messages", value: "\(summary.totalMessages)", icon: "text.bubble.fill")
                    statCard(title: "Total Tokens", value: summary.totalTokens.formatted(), icon: "dial.high.fill")
                    statCard(title: "Active Streak", value: "\(summary.activeStreakDays)d", icon: "flame.fill")
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("12-Week Activity Heatmap")
                        .font(.subheadline.weight(.semibold))
                    let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 12)
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(summary.dailyActivity) { day in
                            RoundedRectangle(cornerRadius: 4)
                                .fill(heatColor(for: day.count))
                                .frame(height: 18)
                        }
                    }
                    HStack {
                        Text("Less").font(.caption2).foregroundStyle(.secondary)
                        Spacer()
                        Text("More").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .padding(16)
                .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 20), display: display)
            }
            .padding(16)
        }
        .navigationTitle("Statistics")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            summary = (try? statsProvider.computeStats()) ?? StatsSummary()
        }
    }

    private func statCard(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
            Text(value)
                .font(.title2.bold().monospacedDigit())
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 18), display: display)
    }

    private func heatColor(for count: Int) -> Color {
        switch count {
        case 0: return Color.white.opacity(0.08)
        case 1...3: return Color.accentColor.opacity(0.32)
        case 4...10: return Color.accentColor.opacity(0.60)
        default: return Color.accentColor.opacity(0.92)
        }
    }
}

// MARK: - Imagine Generator & Persistent Gallery

public struct ImagineGalleryView: View {
    private let settingsStore: any SettingsStoring
    private let keychain: any KeychainStoring
    private let imageGenerator: any ImageGenerating
    private let haptics: any HapticPerforming

    @State private var prompt: String = ""
    @State private var selectedSize: String = "1024x1024"
    @State private var isGenerating: Bool = false
    @State private var errorMessage: String? = nil

    private let sizes = ["1024x1024", "1024x1792", "1792x1024"]

    public init(
        settingsStore: any SettingsStoring,
        keychain: any KeychainStoring,
        imageGenerator: any ImageGenerating,
        haptics: any HapticPerforming
    ) {
        self.settingsStore = settingsStore
        self.keychain = keychain
        self.imageGenerator = imageGenerator
        self.haptics = haptics
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Describe an image to generate...", text: $prompt, axis: .vertical)
                        .lineLimit(2...6)
                        .padding(12)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))

                    Picker("Aspect Size", selection: $selectedSize) {
                        ForEach(sizes, id: \.self) { size in
                            Text(size).tag(size)
                        }
                    }
                    .pickerStyle(.segmented)

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    Button {
                        Task { await generate() }
                    } label: {
                        HStack {
                            Spacer()
                            if isGenerating {
                                ProgressView().tint(.white)
                            } else {
                                Label("Generate Image", systemImage: "wand.and.stars")
                            }
                            Spacer()
                        }
                        .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isGenerating || prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(16)
                .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 20), display: settingsStore.displaySetting)

                if settingsStore.generatedImages.isEmpty {
                    ContentUnavailableView("Gallery Empty", systemImage: "photo.on.rectangle.angled")
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                        ForEach(settingsStore.generatedImages.reversed()) { item in
                            if let uiImage = UIImage(contentsOfFile: item.filePath) {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(height: 170)
                                    .clipShape(RoundedRectangle(cornerRadius: 16))
                                    .contextMenu {
                                        ShareLink(item: Image(uiImage: uiImage), preview: SharePreview(item.prompt, image: Image(uiImage: uiImage)))
                                        Button(role: .destructive) {
                                            try? FileManager.default.removeItem(atPath: item.filePath)
                                            settingsStore.generatedImages.removeAll { $0.id == item.id }
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle("Imagine")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func generate() async {
        errorMessage = nil
        guard let (provider, _) = settingsStore.activeModel() else {
            errorMessage = "Configure a provider and API key in Settings first."
            return
        }
        let apiKey = keychain.loadSecret(forKey: "provider.\(provider.id.uuidString)") ?? ""
        guard !apiKey.isEmpty else {
            errorMessage = "Missing API key for \(provider.name)."
            return
        }
        isGenerating = true
        defer { isGenerating = false }
        do {
            let imgModel = AIModel(modelId: "gpt-image-1", displayName: "Image Model", type: .image)
            let created = try await imageGenerator.generateImage(
                prompt: prompt.trimmingCharacters(in: .whitespacesAndNewlines),
                size: selectedSize,
                provider: provider,
                model: imgModel,
                apiKey: apiKey
            )
            settingsStore.generatedImages.append(created)
            haptics.perform(.success, enabled: settingsStore.displaySetting.enableUIHaptics)
        } catch {
            errorMessage = error.localizedDescription
            haptics.perform(.error, enabled: settingsStore.displaySetting.enableUIHaptics)
        }
    }
}

// MARK: - Memory Management View

public struct MemorySettingsView: View {
    private let assistant: AssistantProfile
    private let memoryManager: any MemoryManaging
    private let onToggleMemory: (Bool) -> Void

    @State private var memories: [AssistantMemory] = []
    @State private var newMemoryText: String = ""
    @State private var enableMemory: Bool

    public init(
        assistant: AssistantProfile,
        memoryManager: any MemoryManaging,
        onToggleMemory: @escaping (Bool) -> Void
    ) {
        self.assistant = assistant
        self.memoryManager = memoryManager
        self.onToggleMemory = onToggleMemory
        self._enableMemory = State(initialValue: assistant.enableMemory)
    }

    public var body: some View {
        List {
            Section {
                Toggle("Enable Memory Injection", isOn: $enableMemory)
                    .onChange(of: enableMemory) { _, newValue in
                        onToggleMemory(newValue)
                    }
            } footer: {
                Text("Core memories are retrieved dynamically for \(assistant.effectiveDisplayName) on every turn.")
            }

            Section("Add Core Memory") {
                HStack {
                    TextField("Remember that...", text: $newMemoryText)
                    Button("Add") {
                        let trimmed = newMemoryText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        if let created = try? memoryManager.addMemory(assistantId: assistant.id, content: trimmed, kind: .core) {
                            memories.insert(created, at: 0)
                            newMemoryText = ""
                        }
                    }
                }
            }

            Section("Stored Memories (\(memories.count))") {
                ForEach(memories) { mem in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(mem.content)
                        Text(mem.createdAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .onDelete { offsets in
                    for idx in offsets {
                        try? memoryManager.deleteMemory(id: memories[idx].id)
                    }
                    memories.remove(atOffsets: offsets)
                }
            }
        }
        .navigationTitle("Memory: \(assistant.effectiveDisplayName)")
        .task {
            memories = (try? memoryManager.fetchMemories(assistantId: assistant.id)) ?? []
        }
    }
}

// MARK: - Android Backup (.zip) Importer View

public struct BackupImportView: View {
    private let backupImporter: any BackupImporting
    private let haptics: any HapticPerforming
    private let hapticsEnabled: Bool

    @State private var showPicker = false
    @State private var isImporting = false
    @State private var report: BackupImportReport? = nil
    @State private var errorMessage: String? = nil

    public init(backupImporter: any BackupImporting, haptics: any HapticPerforming, hapticsEnabled: Bool) {
        self.backupImporter = backupImporter
        self.haptics = haptics
        self.hapticsEnabled = hapticsEnabled
    }

    public var body: some View {
        List {
            Section {
                Button {
                    showPicker = true
                } label: {
                    if isImporting {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Importing Android Backup...")
                        }
                    } else {
                        Label("Import DomChat Android Backup (.zip)", systemImage: "archivebox.fill")
                    }
                }
                .disabled(isImporting)
            } footer: {
                Text("Imports your characters, presets, global regexes, lorebooks, conversations, providers, and Keychain API keys from an Android backup zip.")
            }

            if let errorMessage {
                Section("Error") {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }

            if let report {
                Section("Import Summary") {
                    LabeledContent("Characters", value: "\(report.importedAssistants)")
                    LabeledContent("Conversations", value: "\(report.importedConversations)")
                    LabeledContent("Presets", value: "\(report.importedPresets)")
                    LabeledContent("Lorebooks", value: "\(report.importedLorebooks)")
                    LabeledContent("Providers", value: "\(report.importedProviders)")
                    LabeledContent("API Keys Saved to Keychain", value: "\(report.importedApiKeys)")
                }
            }
        }
        .navigationTitle("Data & Backup")
        .fileImporter(
            isPresented: $showPicker,
            allowedContentTypes: [.zip, .archive, .data],
            allowsMultipleSelection: false
        ) { result in
            Task {
                errorMessage = nil
                report = nil
                isImporting = true
                defer { isImporting = false }
                do {
                    guard let url = try result.get().first else { return }
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: url)
                    report = try await backupImporter.importAndroidBackupZip(data: data)
                    haptics.perform(.success, enabled: hapticsEnabled)
                } catch {
                    errorMessage = error.localizedDescription
                    haptics.perform(.error, enabled: hapticsEnabled)
                }
            }
        }
    }
}
