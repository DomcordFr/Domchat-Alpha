import SwiftUI
import UIKit
import UniformTypeIdentifiers
import DomChatContracts
import DomChatDesignSystem

// MARK: - 1. Statistics Dashboard & 12-Month Activity Heatmap (`MenuPage`, Spec §8.11)

public struct StatsDashboardView: View {
    private let statsProvider: any StatsProviding
    private let display: DisplaySetting

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @State private var summary = StatsSummary()
    @State private var isLoadingStats = true

    public init(statsProvider: any StatsProviding, display: DisplaySetting) {
        self.statsProvider = statsProvider
        self.display = display
    }

    private var dark: Bool { colorScheme == .dark }

    private var weeks: [[StatsDailyActivity]] {
        stride(from: 0, to: summary.dailyActivity.count, by: 7).map { start in
            Array(summary.dailyActivity[start..<min(start + 7, summary.dailyActivity.count)])
        }
    }

    private func compactNumber(_ value: Int) -> String {
        if value >= 1_000_000_000 { return String(format: "%.1fB", Double(value) / 1_000_000_000.0) }
        if value >= 1_000_000 { return String(format: "%.1fM", Double(value) / 1_000_000.0) }
        if value >= 1_000 { return String(format: "%.1fK", Double(value) / 1_000.0) }
        return "\(value)"
    }

    public var body: some View {
        let cal = Calendar.current
        let dark = palette.isDark
        DomChatOneUIScaffold(title: "Statistics") {
            VStack(spacing: 14) {
                // Real 12-Month (53-week x 7-day) Horizontally Scrollable Heatmap
                DomChatSettingsGroup(title: "Activity Heatmap (12 Months)") {
                    VStack(alignment: .leading, spacing: 10) {
                        ScrollViewReader { proxy in
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(alignment: .bottom, spacing: 4) {
                                    ForEach(Array(weeks.enumerated()), id: \.offset) { wIdx, week in
                                        VStack(spacing: 4) {
                                            ForEach(week) { day in
                                                let isToday = cal.isDateInToday(day.date)
                                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                    .fill(heatColor(for: day.count))
                                                    .frame(width: 12, height: 12)
                                                    .overlay {
                                                        if isToday {
                                                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                                .strokeBorder(palette.onSurface, lineWidth: 1.0)
                                                        }
                                                    }
                                            }
                                        }
                                        .id(wIdx)
                                    }
                                }
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                            }
                            .defaultScrollAnchor(.trailing)
                            .onAppear {
                                if let last = weeks.indices.last {
                                    proxy.scrollTo(last, anchor: .trailing)
                                }
                            }
                            .onChange(of: summary.dailyActivity.count) { _, _ in
                                if let last = weeks.indices.last {
                                    proxy.scrollTo(last, anchor: .trailing)
                                }
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .domChatHorizontalFadeEdges(width: 18)

                        HStack {
                            Text("Less").font(.caption2).foregroundStyle(palette.onSurfaceVariant)
                            Spacer()
                            Text("Streak: \(summary.activeStreakDays)d").font(.caption2.weight(.semibold)).foregroundStyle(Color(rgbHex: 0x34D399))
                            Spacer()
                            Text("More").font(.caption2).foregroundStyle(palette.onSurfaceVariant)
                        }
                    }
                    .padding(16)
                }

                // Full-width Conversations Hero Card (1 + 2x2 grid matching Android MenuPage)
                DomChatSettingsGroup(cornerRadius: 16) {
                    HStack(spacing: 14) {
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(palette.onSurface)
                            .frame(width: 38, height: 38)
                            .background(dark ? Color.black : palette.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.5))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Conversations")
                                .font(.caption)
                                .foregroundStyle(palette.onSurfaceVariant)
                            Text("\(summary.totalConversations)")
                                .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(palette.onSurface)
                        }
                        Spacer()
                        Text("\(compactNumber(summary.totalTokens)) total tok")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(palette.onSurfaceVariant)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(dark ? Color.black : palette.surfaceContainerHigh, in: Capsule())
                            .overlay(Capsule().strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.5))
                    }
                    .padding(16)
                }
                .domChatShimmerSweep(active: isLoadingStats, peakAlpha: 0.14, duration: 1.4)
                .domChatEntrance(index: 1, key: "stats-hero")

                // 2x2 Monochrome Metric Grid: Messages / Input Tokens / Output Tokens / Cached Tokens
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    metricCard("Messages", value: compactNumber(summary.totalMessages), icon: "text.bubble")
                        .domChatEntrance(index: 2, key: "stats-msg")
                    metricCard("Input Tokens", value: compactNumber(summary.inputTokens), icon: "arrow.up.circle")
                        .domChatEntrance(index: 3, key: "stats-in")
                    metricCard("Output Tokens", value: compactNumber(summary.outputTokens), icon: "arrow.down.circle")
                        .domChatEntrance(index: 4, key: "stats-out")
                    metricCard("Cached Tokens", value: compactNumber(summary.cachedTokens), icon: "memorychip")
                        .domChatEntrance(index: 5, key: "stats-cached")
                }
                .domChatShimmerSweep(active: isLoadingStats, peakAlpha: 0.14, duration: 1.4)
            }
            .padding(.horizontal, 16)
        }
        .task {
            isLoadingStats = true
            summary = (try? statsProvider.computeStats()) ?? StatsSummary()
            isLoadingStats = false
        }
    }

    private func metricCard(_ title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(palette.onSurface)
                .frame(width: 32, height: 32)
                .background(dark ? Color.black : palette.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.5))
            Text(value)
                .font(.title2.bold().monospacedDigit())
                .foregroundStyle(palette.onSurface)
            Text(title)
                .font(.caption)
                .foregroundStyle(palette.onSurfaceVariant)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(dark ? Color.black : palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.5)
        )
    }

    private func heatColor(for count: Int) -> Color {
        switch count {
        case 0: return dark ? Color.white.opacity(0.09) : Color.black.opacity(0.08)
        case 1...3: return Color(rgbHex: 0x86D6BE).opacity(0.38)
        case 4...10: return Color(rgbHex: 0x86D6BE).opacity(0.68)
        default: return Color(rgbHex: 0x86D6BE)
        }
    }
}

// MARK: - 2. Imagine Generator & Gallery (`ImgGenPage`, Spec §8.11, Async 120fps)

public struct ImagineGalleryView: View {
    private let settingsStore: any SettingsStoring
    private let keychain: any KeychainStoring
    private let imageGenerator: any ImageGenerating
    private let haptics: any HapticPerforming

    @State private var prompt: String = ""
    @State private var selectedSize: String = "1024x1024"
    @State private var isGenerating: Bool = false
    @State private var showSettings = false
    @State private var errorMessage: String? = nil
    @State private var previewImagePath: String? = nil
    @State private var imagePendingDelete: GeneratedImageItem? = nil
    @State private var showDeleteImageConfirm = false
    @State private var activeTab: ImagineTab = .generate

    private enum ImagineTab: String, CaseIterable, Identifiable {
        case generate = "Image Gen"
        case gallery = "Gallery"
        var id: String { rawValue }
    }

    private let sizes = [("Square", "1024x1024"), ("Portrait", "1024x1792"), ("Landscape", "1792x1024")]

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
        ZStack(alignment: .bottom) {
            DomChatOneUIScaffold(
                title: "Imagine",
                bottomChinHeight: 92,
                trailing: {
                    HStack(spacing: 8) {
                        DomChatSegmentedTabs(tabs: ImagineTab.allCases, selection: $activeTab, height: 36, label: \.rawValue)
                            .frame(width: 158)
                        if activeTab == .generate {
                            Button {
                                showSettings = true
                            } label: {
                                Image(systemName: "gearshape")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundStyle(.white)
                                    .frame(width: 38, height: 38)
                                    .background(Color.black, in: Circle())
                                    .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            ) {
                VStack(spacing: 14) {
                    if let errorMessage {
                        DomChatSettingsGroup {
                            DomChatSettingItem(icon: "exclamationmark.triangle.fill", iconColor: .red, title: errorMessage, showDivider: false)
                        }
                        .padding(.horizontal, 16)
                    }

                    if settingsStore.generatedImages.isEmpty {
                        DomChatEmptyStateCard(
                            icon: "photo.on.rectangle.angled",
                            title: "No Generated Images Yet",
                            message: "Describe a scene below to create artwork with your configured image model."
                        )
                        .padding(.horizontal, 16)
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(settingsStore.generatedImages.reversed()) { item in
                                ZStack(alignment: .bottomLeading) {
                                    DomChatLocalImageView(pathOrURL: item.filePath, maxPixelDimension: 520, contentMode: .fill)
                                        .frame(height: 176)
                                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
                                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    Text(item.prompt)
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.88))
                                        .lineLimit(2)
                                        .padding(10)
                                }
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    previewImagePath = item.filePath
                                }
                                .contextMenu {
                                    Button("View Fullscreen") {
                                        previewImagePath = item.filePath
                                    }
                                    Button("Copy Prompt") {
                                        UIPasteboard.general.string = item.prompt
                                        DomChatToastCenter.shared.show("Prompt copied", style: .success)
                                    }
                                    Button(role: .destructive) {
                                        imagePendingDelete = item
                                        showDeleteImageConfirm = true
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 76)
            }

            // FloatingInputBar (`28pt` corners) — visible only in Image Gen mode
            if activeTab == .generate {
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Describe an image to imagine...", text: $prompt, axis: .vertical)
                    .lineLimit(1...4)
                    .foregroundStyle(.white)
                    .padding(.leading, 14)
                    .padding(.vertical, 12)

                Button {
                    DomChatKeyboard.dismiss()
                    Task { await generate() }
                } label: {
                    if isGenerating {
                        ProgressView().tint(.white)
                            .frame(width: 38, height: 38)
                            .background(Color.black, in: Circle())
                            .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                    } else {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(Color.black, in: Circle())
                            .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                    }
                }
                .disabled(isGenerating || prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .padding(5)
            }
            .background(Color.black.opacity(0.90), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.84), value: activeTab)
        .domChatKeyboardDoneToolbar()
        .sheet(isPresented: $showSettings) {
            VStack(spacing: 0) {
                DomChatSheetHeader(title: "Imagine Settings", subtitle: "Aspect ratio & image generation preferences", onClose: { showSettings = false })
                VStack(spacing: 14) {
                    DomChatSettingsGroup(title: "Aspect Ratio") {
                        HStack(spacing: 8) {
                            ForEach(sizes, id: \.1) { label, size in
                                Button(label) { selectedSize = size }
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(selectedSize == size ? .black : .white)
                                    .frame(maxWidth: .infinity).frame(height: 40)
                                    .background(selectedSize == size ? Color.white : Color.white.opacity(0.08), in: Capsule())
                                    .buttonStyle(.plain)
                            }
                        }
                        .padding(14)
                    }
                    Spacer()
                }
                .padding(16)
            }
            .background(Color.black.ignoresSafeArea())
            .presentationDetents([.fraction(0.42)])
            .presentationDragIndicator(.hidden)
        }
        .fullScreenCover(isPresented: Binding(get: { previewImagePath != nil }, set: { if !$0 { previewImagePath = nil } })) {
            if let path = previewImagePath {
                ZoomableImageSheet(path: path)
            }
        }
        .domChatDestructiveConfirm(
            isPresented: $showDeleteImageConfirm,
            title: "Delete Image?",
            message: "Remove this generated artwork from disk and gallery?",
            confirmLabel: "Delete"
        ) {
            guard let item = imagePendingDelete else { return }
            try? FileManager.default.removeItem(atPath: item.filePath)
            settingsStore.generatedImages.removeAll { $0.id == item.id }
            imagePendingDelete = nil
        }
    }

    private func generate() async {
        errorMessage = nil
        let selectedPair: (AIProviderConfig, AIModel)? = settingsStore.imageGenerationModelId.flatMap { targetId in
            for p in settingsStore.providers where p.enabled {
                if let m = p.models.first(where: { $0.id == targetId }) { return (p, m) }
            }
            return nil
        }
        guard let (provider, model) = selectedPair ?? settingsStore.activeModel() else {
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
            let imgModel = selectedPair != nil ? model : AIModel(modelId: "gpt-image-1", displayName: "Image Model", type: .image)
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

// MARK: - 3. Memory & RAG Management (Deep-Link Only Route from ContextSourcesSheet)

public struct MemorySettingsView: View {
    private let assistant: AssistantProfile
    private let memoryManager: any MemoryManaging
    private let settingsStore: (any SettingsStoring)?
    private let onToggleMemory: (Bool) -> Void
    private let onSelectMemoryMode: (MemoryMode) -> Void

    @State private var memories: [AssistantMemory] = []
    @State private var newMemoryText: String = ""
    @State private var debugQuery: String = ""
    @State private var similarityThreshold: Double
    @State private var ragLimit: Double
    @State private var enableMemory: Bool
    @State private var memoryMode: MemoryMode
    @State private var memoryPendingDelete: AssistantMemory? = nil
    @State private var showDeleteMemoryConfirm = false

    public init(
        assistant: AssistantProfile,
        memoryManager: any MemoryManaging,
        settingsStore: (any SettingsStoring)? = nil,
        onToggleMemory: @escaping (Bool) -> Void,
        onSelectMemoryMode: @escaping (MemoryMode) -> Void = { _ in }
    ) {
        self.assistant = assistant
        self.memoryManager = memoryManager
        self.settingsStore = settingsStore
        self.onToggleMemory = onToggleMemory
        self.onSelectMemoryMode = onSelectMemoryMode
        self._enableMemory = State(initialValue: assistant.enableMemory)
        self._memoryMode = State(initialValue: assistant.memoryMode)
        self._similarityThreshold = State(initialValue: settingsStore?.displaySetting.memorySimilarityThreshold ?? 0.35)
        self._ragLimit = State(initialValue: Double(settingsStore?.displaySetting.memoryRagLimit ?? 15))
    }

    private var filteredDebugMemories: [AssistantMemory] {
        let q = debugQuery.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return [] }
        return (try? memoryManager.searchRelevantMemories(assistantId: assistant.id, query: q, limit: Int(ragLimit), minScore: similarityThreshold)) ?? []
    }

    public var body: some View {
        DomChatOneUIScaffold(title: "Memories & RAG", subtitle: assistant.effectiveDisplayName) {
            VStack(spacing: 16) {
                DomChatSettingsGroup(title: "Retrieval Configuration") {
                    DomChatSettingItem(title: "Enable Memory Injection") {
                        DomChatGlassSwitch(isOn: $enableMemory) { onToggleMemory($0) }
                    }
                    DomChatSettingItem(title: "Memory Mode", subtitle: memoryMode.displayName) {
                        Picker("", selection: $memoryMode) {
                            ForEach(MemoryMode.allCases) { mode in Text(mode.displayName).tag(mode) }
                        }
                        .labelsHidden()
                        .tint(.white)
                        .onChange(of: memoryMode) { _, newMode in onSelectMemoryMode(newMode) }
                    }
                    VStack(spacing: 10) {
                        DomChatSlider(
                            value: Binding(
                                get: { similarityThreshold },
                                set: { v in
                                    similarityThreshold = v
                                    settingsStore?.updateDisplaySetting { $0.memorySimilarityThreshold = v }
                                }
                            ),
                            in: 0...1,
                            step: 0.05,
                            label: "Similarity Threshold",
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                        DomChatSlider(
                            value: Binding(
                                get: { ragLimit },
                                set: { v in
                                    ragLimit = v
                                    settingsStore?.updateDisplaySetting { $0.memoryRagLimit = Int(v.rounded()) }
                                }
                            ),
                            in: 5...55,
                            step: 5,
                            label: "RAG Limit",
                            valueFormatter: { $0 > 50 ? "Unlimited" : "\(Int($0)) items" }
                        )
                    }
                    .padding(14)
                }

                DomChatSettingsGroup(title: "Core & Episodic Memories (\(memories.count))") {
                    HStack(spacing: 8) {
                        TextField("Remember that...", text: $newMemoryText)
                            .padding(10)
                            .foregroundStyle(.white)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                        Button("Add") {
                            let trimmed = newMemoryText.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            if let created = try? memoryManager.addMemory(assistantId: assistant.id, content: trimmed, kind: .core, embedding: nil) {
                                memories.insert(created, at: 0)
                                newMemoryText = ""
                            }
                        }
                        .domChatOledButtonStyle(emphasized: true)
                    }
                    .padding(14)

                    if memories.isEmpty {
                        DomChatEmptyStateCard(
                            icon: "brain.head.profile",
                            title: "No Saved Memories",
                            message: "Add a core fact above or let DomChat extract memories automatically."
                        )
                        .padding(.horizontal, 14)
                        .padding(.bottom, 14)
                    } else {
                        ForEach(Array(memories.enumerated()), id: \.element.id) { _, mem in
                            DomChatPhysicsSwipeToDelete(
                                baseCornerRadius: 12,
                                onDelete: {
                                    try? memoryManager.deleteMemory(id: mem.id)
                                    memories.removeAll { $0.id == mem.id }
                                }
                            ) {
                                DomChatSettingItem(
                                    title: mem.content,
                                    subtitle: "\(mem.kind == .core ? "CORE" : "ADAPTIVE") · \(mem.createdAt.formatted(date: .abbreviated, time: .shortened))",
                                    showDivider: false
                                ) {
                                    Button(role: .destructive) {
                                        memoryPendingDelete = mem
                                        showDeleteMemoryConfirm = true
                                    } label: { Image(systemName: "trash").font(.caption).foregroundStyle(.white.opacity(0.45)) }
                                    .buttonStyle(.plain)
                                }
                                .background(Color.black)
                            }
                        }
                    }
                }

                DomChatSettingsGroup(title: "Memory Debugger") {
                    VStack(alignment: .leading, spacing: 8) {
                        DomChatSearchBar(text: $debugQuery, placeholder: "Test retrieval query...")
                        ForEach(filteredDebugMemories) { hit in
                            Text("• \(hit.content)")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.80))
                        }
                    }
                    .padding(14)
                }
            }
            .padding(.horizontal, 16)
        }
        .domChatKeyboardDoneToolbar()
        .task {
            memories = (try? memoryManager.fetchMemories(assistantId: assistant.id)) ?? []
        }
        .domChatDestructiveConfirm(
            isPresented: $showDeleteMemoryConfirm,
            title: "Delete Memory?",
            message: "Remove this memory entry from \(assistant.effectiveDisplayName)?",
            confirmLabel: "Delete"
        ) {
            guard let target = memoryPendingDelete else { return }
            try? memoryManager.deleteMemory(id: target.id)
            memories.removeAll { $0.id == target.id }
            memoryPendingDelete = nil
        }
    }
}

// MARK: - 4. Backup & Restore (`BackupPage`, Spec §8.10)

public struct BackupImportView: View {
    private let backupImporter: any BackupImporting
    private let settingsStore: (any SettingsStoring)?
    private let haptics: any HapticPerforming
    private let hapticsEnabled: Bool

    @State private var showPicker = false
    @State private var showCustomExportSheet = false
    @State private var isImporting = false
    @State private var isExporting = false
    @State private var report: BackupImportReport? = nil
    @State private var exportOptions = BackupExportOptions()
    @State private var exportedZipURL: URL? = nil
    @State private var errorMessage: String? = nil

    public init(backupImporter: any BackupImporting, settingsStore: (any SettingsStoring)? = nil, haptics: any HapticPerforming, hapticsEnabled: Bool) {
        self.backupImporter = backupImporter
        self.settingsStore = settingsStore
        self.haptics = haptics
        self.hapticsEnabled = hapticsEnabled
    }

    public var body: some View {
        DomChatOneUIScaffold(title: "Backup and Restore") {
            VStack(spacing: 16) {
                DomChatSettingsGroup(title: "Backup & Restore", cornerRadius: 16) {
                    DomChatSettingItem(
                        icon: "archivebox",
                        iconColor: .white,
                        title: isExporting ? "Exporting Full Backup..." : "Export All-in-One Full Backup",
                        subtitle: "Characters, chats, lorebooks, providers & settings (.zip)",
                        showDivider: false,
                        action: {
                            exportOptions = BackupExportOptions()
                            Task { await runExport() }
                        }
                    )
                    DomChatSettingItem(
                        icon: "checklist",
                        iconColor: .white,
                        title: "Custom Export...",
                        subtitle: "Choose specific categories (Roleplay data only)",
                        showDivider: false,
                        action: { showCustomExportSheet = true }
                    )
                    DomChatSettingItem(
                        icon: "square.and.arrow.down",
                        iconColor: .white,
                        title: isImporting ? "Importing Backup..." : "Import Backup File (.zip)",
                        subtitle: "Restore Android or iOS portable backup archive",
                        showDivider: false,
                        action: { showPicker = true }
                    )
                    if let exportedZipURL {
                        ShareLink(item: exportedZipURL) {
                            DomChatSettingItem(icon: "arrow.up.doc", iconColor: .white, title: "Share DomChat_Backup.zip", showDivider: false)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if let report {
                    DomChatSettingsGroup(title: "Last Import Summary", cornerRadius: 16) {
                        DomChatSettingItem(title: "Characters & Personas", subtitle: "\(report.importedAssistants) characters · \(report.importedPersonas) personas", showDivider: false)
                        DomChatSettingItem(title: "Chats & Messages", subtitle: "\(report.importedConversations) chats · \(report.importedMessages) messages", showDivider: false)
                        DomChatSettingItem(title: "Presets, Lorebooks & Keys", subtitle: "\(report.importedPresets) presets · \(report.importedLorebooks) books · \(report.importedApiKeys) keys", showDivider: false)
                    }
                }

                if let errorMessage {
                    DomChatSettingsGroup {
                        DomChatSettingItem(icon: "exclamationmark.triangle.fill", iconColor: .red, title: errorMessage, showDivider: false)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .sheet(isPresented: $showCustomExportSheet) {
            VStack(spacing: 0) {
                DomChatSheetHeader(title: "Export Content Selection", subtitle: "Select items to include in archive", onClose: { showCustomExportSheet = false })
                ScrollView {
                    VStack(spacing: 14) {
                        DomChatSettingsGroup(cornerRadius: 16) {
                            DomChatSettingItem(title: "Characters", showDivider: false) { DomChatGlassSwitch(isOn: $exportOptions.includeAssistants) }
                            DomChatSettingItem(title: "Chats & Messages", showDivider: false) { DomChatGlassSwitch(isOn: $exportOptions.includeConversations) }
                            DomChatSettingItem(title: "Presets & Providers", showDivider: false) { DomChatGlassSwitch(isOn: $exportOptions.includePresets) }
                            DomChatSettingItem(title: "Lorebooks & World Info", showDivider: false) { DomChatGlassSwitch(isOn: $exportOptions.includeLorebooks) }
                            DomChatSettingItem(title: "App Settings & Personas", showDivider: false) { DomChatGlassSwitch(isOn: $exportOptions.includeSettings) }
                            DomChatSettingItem(title: "API Keys (Sensitive)", showDivider: false) { DomChatGlassSwitch(isOn: $exportOptions.includeApiKeys) }
                        }
                    }
                    .padding(16)
                }
                Button {
                    showCustomExportSheet = false
                    Task { await runExport() }
                } label: {
                    Text("Export Selected")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                }
                .buttonStyle(.plain)
                .padding(16)
            }
            .background(Color.black.ignoresSafeArea())
            .presentationDetents([.fraction(0.68), .large])
            .presentationDragIndicator(.hidden)
        }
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
                    DomChatToastCenter.shared.show("Backup restored successfully", style: .success)
                } catch {
                    errorMessage = error.localizedDescription
                    haptics.perform(.error, enabled: hapticsEnabled)
                }
            }
        }
    }

    private func runExport() async {
        isExporting = true
        errorMessage = nil
        defer { isExporting = false }
        do {
            let zipData = try await backupImporter.exportBackupZip(options: exportOptions)
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("DomChat_Backup.zip")
            try zipData.write(to: tmp, options: .atomic)
            exportedZipURL = tmp
            haptics.perform(.success, enabled: hapticsEnabled)
            DomChatToastCenter.shared.show("Generated DomChat_Backup.zip", style: .success)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 5. Standalone Storage & Cache (`SettingChatStoragePage.kt`)

public struct StorageCacheView: View {
    private let backupImporter: any BackupImporting
    private let settingsStore: (any SettingsStoring)?
    private let haptics: any HapticPerforming
    private let hapticsEnabled: Bool

    @State private var storage = StorageUsageBreakdown()
    @State private var resolutionIdx: Double = 4
    @State private var autoDeleteIdx: Double = 0
    @State private var showAllCategories = false

    private let resolutionValues: [Int?] = [nil, 512, 640, 768, 960, 1024, 1280, 1600, 1920, 2048, 2560, 3072, 4096]
    private let resolutionLabels = ["Original", "512px", "640px", "768px", "960px", "1024px", "1280px", "1600px", "1920px", "2048px", "2560px", "3072px", "4096px"]
    private let autoDeleteValues: [Int?] = [nil, 7, 30, 90, 180]
    private let autoDeleteLabels = ["Off", "7 days", "30 days", "90 days", "180 days"]

    public init(
        backupImporter: any BackupImporting,
        settingsStore: (any SettingsStoring)? = nil,
        haptics: any HapticPerforming,
        hapticsEnabled: Bool
    ) {
        self.backupImporter = backupImporter
        self.settingsStore = settingsStore
        self.haptics = haptics
        self.hapticsEnabled = hapticsEnabled
    }

    public var body: some View {
        DomChatOneUIScaffold(title: "Storage & Cache") {
            VStack(spacing: 16) {
                // Hero Storage Card (matches AppStorageHeroCard in SettingChatStoragePage.kt)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "internaldrive")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("App Storage Used")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.75))
                        Spacer()
                    }
                    Text(fmt(storage.totalBytes))
                        .font(.system(size: 32, weight: .heavy).monospacedDigit())
                        .foregroundStyle(.white)

                    let total = max(Int64(1), storage.totalBytes)
                    GeometryReader { geo in
                        HStack(spacing: 2) {
                            storageSegment(width: geo.size.width * CGFloat(storage.databaseBytes) / CGFloat(total), opacity: 0.92)
                            storageSegment(width: geo.size.width * CGFloat(storage.avatarsBytes) / CGFloat(total), opacity: 0.62)
                            storageSegment(width: geo.size.width * CGFloat(storage.wallpapersBytes) / CGFloat(total), opacity: 0.36)
                            Spacer(minLength: 0)
                        }
                    }
                    .frame(height: 6)
                    .background(Color.white.opacity(0.10), in: Capsule())
                    .clipShape(Capsule())

                    Text("\(fmt(storage.databaseBytes)) db · \(fmt(storage.avatarsBytes)) avatars · \(fmt(storage.wallpapersBytes)) wallpapers")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.60))
                }
                .padding(16)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))

                DomChatSettingsGroup(title: "App Storage Breakdown", cornerRadius: 16) {
                    DomChatSettingItem(icon: "cylinder", iconColor: .white, title: "Databases & Conversations", subtitle: fmt(storage.databaseBytes), showDivider: false)
                    DomChatSettingItem(icon: "person.crop.circle", iconColor: .white, title: "Avatars & Card Art", subtitle: fmt(storage.avatarsBytes), showDivider: false)
                    DomChatSettingItem(
                        icon: showAllCategories ? "chevron.up" : "folder",
                        iconColor: .white,
                        title: showAllCategories ? "Hide more categories" : "Show more categories",
                        subtitle: showAllCategories ? "Collapse secondary storage details" : "1 additional category",
                        showDivider: false,
                        action: {
                            haptics.perform(.pop, enabled: hapticsEnabled)
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                                showAllCategories.toggle()
                            }
                        }
                    )
                    if showAllCategories {
                        DomChatSettingItem(icon: "photo", iconColor: .white, title: "Wallpapers & Backgrounds", subtitle: fmt(storage.wallpapersBytes), showDivider: false)
                    }
                }

                DomChatSettingsGroup(title: "Chat Media Settings", cornerRadius: 16) {
                    VStack(spacing: 12) {
                        DomChatSlider(
                            value: Binding(
                                get: { resolutionIdx },
                                set: { v in
                                    resolutionIdx = v
                                    let idx = min(resolutionValues.count - 1, max(0, Int(v.rounded())))
                                    settingsStore?.updateDisplaySetting { $0.uploadMaxResolution = resolutionValues[idx] }
                                }
                            ),
                            in: 0...Double(resolutionLabels.count - 1),
                            step: 1,
                            label: "Upload Max Resolution",
                            valueFormatter: { resolutionLabels[min(resolutionLabels.count - 1, max(0, Int($0.rounded())))] }
                        )
                        DomChatSlider(
                            value: Binding(
                                get: { autoDeleteIdx },
                                set: { v in
                                    autoDeleteIdx = v
                                    let idx = min(autoDeleteValues.count - 1, max(0, Int(v.rounded())))
                                    settingsStore?.updateDisplaySetting { $0.autoDeleteChatDays = autoDeleteValues[idx] }
                                }
                            ),
                            in: 0...Double(autoDeleteLabels.count - 1),
                            step: 1,
                            label: "Delete old chat images",
                            valueFormatter: { autoDeleteLabels[min(autoDeleteLabels.count - 1, max(0, Int($0.rounded())))] }
                        )
                    }
                    .padding(14)
                }

                Button {
                    backupImporter.clearCachedMedia()
                    storage = backupImporter.computeStorageBreakdown()
                    haptics.perform(.pop, enabled: hapticsEnabled)
                    DomChatToastCenter.shared.show("Cleared temporary cache", style: .success)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "trash")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Clear Temporary Attachment Cache")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
        }
        .onAppear {
            storage = backupImporter.computeStorageBreakdown()
            if let res = settingsStore?.displaySetting.uploadMaxResolution ?? nil,
               let idx = resolutionValues.firstIndex(where: { $0 == res }) {
                resolutionIdx = Double(idx)
            } else {
                resolutionIdx = 0
            }
            if let days = settingsStore?.displaySetting.autoDeleteChatDays ?? nil,
               let idx = autoDeleteValues.firstIndex(where: { $0 == days }) {
                autoDeleteIdx = Double(idx)
            } else {
                autoDeleteIdx = 0
            }
        }
    }

    private func storageSegment(width: CGFloat, opacity: Double) -> some View {
        Rectangle()
            .fill(Color.white.opacity(opacity))
            .frame(width: max(width > 0 ? 3 : 0, width))
    }

    private func fmt(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
