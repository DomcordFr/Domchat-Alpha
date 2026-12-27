import SwiftUI
import UIKit
import PhotosUI
import DomChatContracts
import DomChatDesignSystem

// MARK: - 1. Three-Tab "Add to Chat" Sheet (Media | Roleplay | Models, 232pt <-> 400pt Animated Height)

public enum AddToChatTab: String, CaseIterable, Identifiable, Sendable {
    case media = "Media"
    case roleplay = "Roleplay"
    case models = "Models"
    public var id: String { rawValue }
}

public enum AddToChatAction: Sendable {
    case pickPhotos
    case pickFiles
    case pickCamera
    case creatorNotes
    case promptPresets
    case authorsNote
    case lorebooks
    case wallpaperEffects
    case textStyling
    case selectModel
    case contextBudget
    case reasoning
    case samplers
    case streamingAnimation
}

public struct AddToChatSheet: View {
    private let assistant: AssistantProfile
    private let hasLorebooks: Bool
    private let supportsReasoning: Bool
    private let activeModelName: String
    private let onAction: (AddToChatAction) -> Void
    private let onClose: () -> Void

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTab: AddToChatTab = .media

    private let activeLorebookCount: Int
    private let activeAuthorNoteDepth: Int?
    private let activeTemperature: Double?

    public init(
        assistant: AssistantProfile,
        hasLorebooks: Bool,
        supportsReasoning: Bool,
        activeModelName: String,
        activeLorebookCount: Int = 0,
        activeAuthorNoteDepth: Int? = nil,
        activeTemperature: Double? = nil,
        onAction: @escaping (AddToChatAction) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.assistant = assistant
        self.hasLorebooks = hasLorebooks
        self.supportsReasoning = supportsReasoning
        self.activeModelName = activeModelName
        self.activeLorebookCount = activeLorebookCount
        self.activeAuthorNoteDepth = activeAuthorNoteDepth
        self.activeTemperature = activeTemperature
        self.onAction = onAction
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(
                title: "Add to Chat",
                subtitle: "Quick attachments, roleplay tools & model controls",
                onClose: onClose
            )

            DomChatSegmentedTabs(tabs: AddToChatTab.allCases, selection: $selectedTab, height: 42, label: { $0.rawValue })
                .padding(.horizontal, 16)
                .padding(.top, 12)

            TabView(selection: $selectedTab) {
                ScrollView {
                    VStack(spacing: 10) {
                        actionRow("Photos", subtitle: "Import images into the chat", icon: "photo.on.rectangle") {
                            onAction(.pickPhotos)
                        }
                        actionRow("Files", subtitle: "Attach documents and files", icon: "folder") {
                            onAction(.pickFiles)
                        }
                        actionRow("Camera", subtitle: "Capture a photo for the chat", icon: "camera") {
                            onAction(.pickCamera)
                        }
                    }
                    .padding(16)
                }
                .tag(AddToChatTab.media)

                ScrollView {
                    VStack(spacing: 10) {
                        if let notes = assistant.creatorNotes, !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            actionRow("Creator Notes", subtitle: "Inspect card bio & creator guidance", icon: "info.circle") {
                                onAction(.creatorNotes)
                            }
                        }
                        actionRow("Prompt Presets", subtitle: "Switch SillyTavern presets & toggle blocks", icon: "slider.horizontal.3") {
                            onAction(.promptPresets)
                        }
                        actionRow(
                            "Author's Note",
                            subtitle: activeAuthorNoteDepth.map { "Active at depth \($0)" } ?? "Inject directive at configurable chat depth",
                            icon: "pin"
                        ) {
                            onAction(.authorsNote)
                        }
                        if hasLorebooks {
                            actionRow(
                                "Lorebooks",
                                subtitle: activeLorebookCount > 0 ? "\(activeLorebookCount) active for this chat" : "Toggle World Info books for this chat",
                                icon: "book.closed"
                            ) {
                                onAction(.lorebooks)
                            }
                        }
                        actionRow("Wallpaper & Effects", subtitle: "Per-chat background, blur & dimming", icon: "photo.artframe") {
                            onAction(.wallpaperEffects)
                        }
                        actionRow("Text Styling", subtitle: "Custom *action*, \"dialogue\" & markdown colors", icon: "paintbrush.pointed") {
                            onAction(.textStyling)
                        }
                    }
                    .padding(16)
                }
                .domChatFadeEdges(topHeight: 10, bottomHeight: 24)
                .tag(AddToChatTab.roleplay)

                ScrollView {
                    VStack(spacing: 10) {
                        actionRow("Select Model", subtitle: activeModelName, icon: "cpu") {
                            onAction(.selectModel)
                        }
                        actionRow("Context & Token Budget", subtitle: "Allocate window, history & compaction", icon: "gauge.with.needle") {
                            onAction(.contextBudget)
                        }
                        if supportsReasoning {
                            actionRow("Thinking & Reasoning", subtitle: "Adjust reasoning effort or token budget", icon: "brain.head.profile") {
                                onAction(.reasoning)
                            }
                        }
                        actionRow(
                            "Samplers & Generation",
                            subtitle: activeTemperature.map { String(format: "Temp %.2f · Top-P, Top-K & Min-P", $0) } ?? "Temperature, Top-P, Top-K, Min-P & penalties",
                            icon: "dial.medium"
                        ) {
                            onAction(.samplers)
                        }
                        actionRow("Streaming Animation", subtitle: "Smooth fade duration & fluid stream", icon: "sparkles") {
                            onAction(.streamingAnimation)
                        }
                    }
                    .padding(16)
                }
                .domChatFadeEdges(topHeight: 10, bottomHeight: 24)
                .tag(AddToChatTab.models)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: selectedTab == .media ? 232 : 400)
            .animation(.spring(response: 0.34, dampingFraction: 0.84), value: selectedTab)
        }
        .background(palette.background.ignoresSafeArea())
    }

    private func actionRow(_ title: String, subtitle: String, icon: String, action: @escaping () -> Void) -> some View {
        let dark = colorScheme == .dark
        return Button {
            DomChatKeyboard.dismiss()
            onClose()
            action()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(palette.onSurface)
                    .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(palette.onSurface)
                    Text(subtitle).font(.caption).foregroundStyle(palette.onSurfaceVariant).lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(palette.onSurfaceVariant.opacity(0.55))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(dark ? Color.black : palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 2. Interactive Context Usage Popup (`ContextUsagePopupContent`)

public struct ContextUsagePopupSheet: View {
    private let breakdown: ContextUsageBreakdown
    private let modelName: String
    private let settingsStore: any SettingsStoring
    private let haptics: any HapticPerforming
    private let onExportChat: (() -> Void)?
    private let onClose: () -> Void

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @State private var isEditMode = false
    @State private var customWindowLimit: Double

    public init(
        breakdown: ContextUsageBreakdown,
        modelName: String,
        settingsStore: any SettingsStoring,
        haptics: any HapticPerforming,
        onExportChat: (() -> Void)? = nil,
        onClose: @escaping () -> Void
    ) {
        self.breakdown = breakdown
        self.modelName = modelName
        self.settingsStore = settingsStore
        self.haptics = haptics
        self.onExportChat = onExportChat
        self.onClose = onClose
        self._customWindowLimit = State(initialValue: Double(breakdown.totalCapacityTokens))
    }

    private var remainingPct: Int {
        max(0, Int(((1.0 - breakdown.utilizationFraction) * 100).rounded()))
    }

    private func compactTok(_ n: Int) -> String {
        if n >= 1024 {
            let k = Double(n) / 1024.0
            return k >= 100 ? String(format: "%.0fk", k) : String(format: "%.1fk", k)
        }
        return "\(n)"
    }

    public var body: some View {
        let dark = colorScheme == .dark
        let subtleBorder = dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder
        VStack(spacing: 12) {
            DomChatSheetDragHandle()

            // Animated Header
            HStack(alignment: .firstTextBaseline) {
                Text(isEditMode ? "Target Limit: \(Int(customWindowLimit / 1024))k" : "\(compactTok(breakdown.usedInputTokens)) of \(compactTok(breakdown.totalCapacityTokens)) tokens")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(palette.onSurface)
                Spacer()
                Text(isEditMode ? "Floor: 8k" : "\(remainingPct)% available")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(palette.onSurfaceVariant)
            }

            // Interactive 18pt Stacked Capsule Bar + Edit/Reset Long Press
            HStack(spacing: 10) {
                GeometryReader { geo in
                    let w = max(1, geo.size.width)
                    let total = max(1, Double(breakdown.totalCapacityTokens))
                    let sysW = w * CGFloat(Double(breakdown.systemAndCharacterTokens) / total)
                    let loreW = w * CGFloat(Double(breakdown.lorebookAndPresetTokens) / total)
                    let memW = w * CGFloat(Double(breakdown.memoryTokens) / total)
                    let histW = w * CGFloat(Double(breakdown.historyTokens) / total)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.10))
                        HStack(spacing: 1) {
                            Rectangle().fill(Color(rgbHex: 0x3B82F6)).frame(width: max(2, sysW))
                            Rectangle().fill(Color(rgbHex: 0xF59E0B)).frame(width: max(1, loreW))
                            Rectangle().fill(Color(rgbHex: 0x8B5CF6)).frame(width: max(1, memW))
                            Rectangle().fill(Color(rgbHex: 0x10B981)).frame(width: max(2, histW))
                        }
                        .clipShape(Capsule())

                        if isEditMode {
                            let frac = max(0.08, min(1.0, customWindowLimit / 262_144.0))
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.white)
                                .frame(width: 8, height: 24)
                                .offset(x: max(0, min(w - 8, w * frac - 4)))
                        }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { val in
                                guard isEditMode else { return }
                                let frac = max(0.06, min(1.0, val.location.x / w))
                                customWindowLimit = (frac * 262_144.0 / 4096.0).rounded() * 4096.0
                            }
                            .onEnded { _ in
                                if isEditMode {
                                    settingsStore.updateDisplaySetting { $0.contextBudgetConfig.maxContextTokens = Int(customWindowLimit) }
                                }
                            }
                    )
                }
                .frame(height: 18)

                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                        isEditMode.toggle()
                    }
                } label: {
                    Image(systemName: isEditMode ? "xmark" : "pencil")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(Color.black, in: Circle())
                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.6).onEnded { _ in
                        settingsStore.updateDisplaySetting { $0.contextBudgetConfig.maxContextTokens = 131_072 }
                        customWindowLimit = 131_072
                        haptics.perform(.success, enabled: settingsStore.displaySetting.enableUIHaptics)
                        DomChatToastCenter.shared.show("Reset context window to 128k default", style: .success)
                    }
                )
            }

            // Colored Legend
            HStack(spacing: 12) {
                legend(Color(rgbHex: 0x3B82F6), "System \(breakdown.systemAndCharacterTokens)")
                legend(Color(rgbHex: 0x10B981), "History \(breakdown.historyTokens)")
                legend(Color(rgbHex: 0xF59E0B), "Lore \(breakdown.lorebookAndPresetTokens)")
                legend(Color(rgbHex: 0x8B5CF6), "Mem \(breakdown.memoryTokens)")
            }

            // Details Card
            VStack(spacing: 8) {
                HStack {
                    Text("Confidence")
                        .font(.caption)
                        .foregroundStyle(palette.onSurfaceVariant)
                    Spacer()
                    let isCounted = breakdown.lastObservedPromptTokens != nil
                    Text(isCounted ? "Provider counted" : "Estimated")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(isCounted ? Color(rgbHex: 0x34D399) : Color(rgbHex: 0xF59E0B))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background((isCounted ? Color(rgbHex: 0x34D399) : Color(rgbHex: 0xF59E0B)).opacity(0.16), in: Capsule())
                }
                detailRow("Active Model", modelName)
                detailRow("Total Window", "\(breakdown.totalCapacityTokens.formatted()) tok")
                detailRow("Available Input", "\(max(0, breakdown.totalCapacityTokens - breakdown.reservedResponseTokens - breakdown.usedInputTokens).formatted()) tok")
                if breakdown.attachmentTokens > 0 {
                    detailRow("Attachments", "\(breakdown.attachmentTokens.formatted()) tok")
                }
                detailRow("Reserved Output", "\(breakdown.reservedResponseTokens.formatted()) tok")
                detailRow("Chat Messages", "\(breakdown.visibleMessageCount) / \(breakdown.totalMessageCount)")
                if let p = breakdown.lastObservedPromptTokens, let c = breakdown.lastObservedCompletionTokens {
                    detailRow("Last Billed", "\(p.formatted()) in · \(c.formatted()) out")
                }
            }
            .padding(12)
            .background(dark ? palette.surfaceContainer : palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(subtleBorder, lineWidth: 0.5))

            if let onExportChat {
                Button(action: onExportChat) {
                    Label("Export Chat", systemImage: "square.and.arrow.up")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.onSurface)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(dark ? palette.surfaceContainer : palette.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(subtleBorder, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 20)
        .background(palette.background.ignoresSafeArea())
    }

    private func legend(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).font(.caption2.monospacedDigit()).foregroundStyle(palette.onSurfaceVariant)
        }
    }

    private func detailRow(_ left: String, _ right: String) -> some View {
        HStack {
            Text(left).font(.caption).foregroundStyle(palette.onSurfaceVariant)
            Spacer()
            Text(right).font(.caption.monospacedDigit().weight(.semibold)).foregroundStyle(palette.onSurface)
        }
    }
}

// MARK: - 3. ContextSourcesSheet (75% Detent -> Deep-Links into Memory or Lorebook)

public struct ContextSourcesSheet: View {
    private let message: ChatMessage
    private let assistant: AssistantProfile
    private let settingsStore: any SettingsStoring
    private let onOpenLorebook: ((UUID) -> Void)?
    private let onOpenMemory: (() -> Void)?
    private let onClose: () -> Void

    public init(
        message: ChatMessage,
        assistant: AssistantProfile,
        settingsStore: any SettingsStoring,
        onOpenLorebook: ((UUID) -> Void)? = nil,
        onOpenMemory: (() -> Void)? = nil,
        onClose: @escaping () -> Void
    ) {
        self.message = message
        self.assistant = assistant
        self.settingsStore = settingsStore
        self.onOpenLorebook = onOpenLorebook
        self.onOpenMemory = onOpenMemory
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Context Sources", subtitle: "Memories & lorebook entries injected into this turn", onClose: onClose)

            ScrollView {
                VStack(spacing: 14) {
                    DomChatSettingsGroup(title: "Memories (\(message.usedMemoryCount))") {
                        DomChatSettingItem(
                            icon: "brain.head.profile",
                            iconColor: .white,
                            title: message.usedMemoryCount > 0 ? "\(message.usedMemoryCount) recalled memories" : "No memories recalled",
                            subtitle: "Tap to inspect or edit \(assistant.effectiveDisplayName)'s memory & RAG",
                            showDivider: false,
                            action: {
                                onClose()
                                onOpenMemory?()
                            }
                        ) {
                            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.45))
                        }
                    }

                    DomChatSettingsGroup(title: "Lorebook Entries (\(message.usedLorebookNames.count))") {
                        if message.usedLorebookNames.isEmpty {
                            DomChatSettingItem(
                                icon: "book.closed.fill",
                                iconColor: .white.opacity(0.5),
                                title: "No lorebook entries triggered",
                                subtitle: "Attached lorebooks scan recent messages dynamically",
                                showDivider: false
                            )
                        } else {
                            ForEach(Array(message.usedLorebookNames.enumerated()), id: \.offset) { idx, name in
                                let matchedBook = settingsStore.lorebooks.first { lb in
                                    lb.name == name || lb.entries.contains { $0.name == name }
                                }
                                DomChatSettingItem(
                                    icon: "book.closed.fill",
                                    iconColor: .white,
                                    title: name,
                                    subtitle: matchedBook?.name ?? "Tap to open Lorebook Editor",
                                    showDivider: idx < message.usedLorebookNames.count - 1,
                                    action: {
                                        if let id = matchedBook?.id {
                                            onClose()
                                            onOpenLorebook?(id)
                                        }
                                    }
                                ) {
                                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.45))
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .domChatFadeEdges(topHeight: 12, bottomHeight: 24)
        }
        .background(Color.black.ignoresSafeArea())
    }
}

// MARK: - 4. Author's Note, Samplers, Per-Chat Wallpaper, Inline Text Styling, Streaming Animation

public struct AuthorsNoteSheet: View {
    @State private var note: String
    @State private var depth: Double
    let onSave: (String, Int) -> Void
    let onClose: () -> Void

    public init(initialNote: String, initialDepth: Int, onSave: @escaping (String, Int) -> Void, onClose: @escaping () -> Void) {
        self._note = State(initialValue: initialNote)
        self._depth = State(initialValue: Double(initialDepth))
        self.onSave = onSave
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Author's Note", subtitle: "Inject directives into conversation depth", onClose: onClose)
            ScrollView {
                VStack(spacing: 14) {
                    DomChatSettingsGroup {
                        VStack(spacing: 12) {
                            TextField("Author's Note Directive", text: $note, axis: .vertical)
                                .lineLimit(5...10)
                                .padding(12)
                                .foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                            DomChatSlider(
                                value: $depth,
                                in: 0...10,
                                step: 1,
                                label: "Injection Depth",
                                valueFormatter: { "\(Int($0)) messages from bottom" }
                            )
                        }
                        .padding(14)
                    }
                }
                .padding(16)
            }
            .domChatFadeEdges(topHeight: 12, bottomHeight: 36)

            HStack(spacing: 12) {
                Button("Cancel", action: onClose)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Color.black, in: Capsule())
                    .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                    .foregroundStyle(.white)
                    .buttonStyle(.plain)
                Button("Save") {
                    DomChatKeyboard.dismiss()
                    onSave(note, Int(depth.rounded()))
                    onClose()
                }
                .frame(maxWidth: .infinity).frame(height: 46)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                .foregroundStyle(.white)
                .fontWeight(.bold)
                .buttonStyle(.plain)
            }
            .padding(16)
        }
        .background(Color.black.ignoresSafeArea())
        .domChatKeyboardDoneToolbar()
    }
}

public struct ChatSamplersSheet: View {
    @State private var temp: Double
    @State private var topK: Double
    @State private var minP: Double
    @State private var topP: Double
    @State private var freqPen: Double
    @State private var presPen: Double
    @State private var repPen: Double
    let onApply: (Double, Int, Double, Double, Double, Double, Double) -> Void
    let onClose: () -> Void

    public init(
        conversation: Conversation,
        assistant: AssistantProfile,
        onApply: @escaping (Double, Int, Double, Double, Double, Double, Double) -> Void,
        onClose: @escaping () -> Void
    ) {
        self._temp = State(initialValue: conversation.overrideTemperature ?? assistant.temperature ?? 0.8)
        self._topK = State(initialValue: Double(conversation.overrideTopK ?? assistant.topK ?? 0))
        self._minP = State(initialValue: conversation.overrideMinP ?? assistant.minP ?? 0.0)
        self._topP = State(initialValue: conversation.overrideTopP ?? assistant.topP ?? 0.95)
        self._freqPen = State(initialValue: conversation.overrideFrequencyPenalty ?? assistant.frequencyPenalty ?? 0.0)
        self._presPen = State(initialValue: conversation.overridePresencePenalty ?? assistant.presencePenalty ?? 0.0)
        self._repPen = State(initialValue: conversation.overrideRepetitionPenalty ?? assistant.repetitionPenalty ?? 1.0)
        self.onApply = onApply
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Samplers & Generation", subtitle: "Fine-tune model temperature, Top-P, and penalties", onClose: onClose)
            ScrollView {
                VStack(spacing: 10) {
                    DomChatSlider(value: $temp, in: 0...2, step: 0.05, label: "Temperature", stickyPoints: [0.7, 1.0], valueFormatter: { String(format: "%.2f", $0) })
                    DomChatSlider(value: $topK, in: 0...100, step: 1, label: "Top-K", valueFormatter: { $0 == 0 ? "Off (Default)" : "\(Int($0))" })
                    DomChatSlider(value: $minP, in: 0...1, step: 0.025, label: "Min-P Sampling", valueFormatter: { String(format: "%.2f", $0) })
                    DomChatSlider(value: $topP, in: 0...1, step: 0.05, label: "Top-P", valueFormatter: { String(format: "%.2f", $0) })
                    DomChatSlider(value: $freqPen, in: -2...2, step: 0.05, label: "Frequency Penalty", stickyPoints: [0], valueFormatter: { String(format: "%.2f", $0) })
                    DomChatSlider(value: $presPen, in: -2...2, step: 0.05, label: "Presence Penalty", stickyPoints: [0], valueFormatter: { String(format: "%.2f", $0) })
                    DomChatSlider(value: $repPen, in: 1...2, step: 0.05, label: "Repetition Penalty", stickyPoints: [1.0, 1.1], valueFormatter: { String(format: "%.2f", $0) })
                }
                .padding(16)
            }
            .domChatFadeEdges(topHeight: 16, bottomHeight: 36)

            HStack(spacing: 8) {
                Button("Reset to Defaults") {
                    temp = 0.8; topK = 0; minP = 0.0; topP = 0.95; freqPen = 0.0; presPen = 0.0; repPen = 1.0
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.80))
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(Color.white.opacity(0.08), in: Capsule())
                .buttonStyle(.plain)

                Spacer()

                Button("Cancel", action: onClose)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .background(Color.black, in: Capsule())
                    .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                    .buttonStyle(.plain)

                Button("Apply") {
                    onApply(temp, Int(topK.rounded()), minP, topP, freqPen, presPen, repPen)
                    onClose()
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(height: 44)
                .background(Color.black, in: Capsule())
                .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                .buttonStyle(.plain)
            }
            .padding(16)
        }
        .background(Color.black.ignoresSafeArea())
    }
}

public struct PerChatWallpaperSheet: View {
    @State private var path: String?
    @State private var blurStyle: BlurStylePreference
    @State private var blurRadius: Double
    @State private var blurHeightFraction: Double
    @State private var dim: Double
    @State private var showPicker = false
    @State private var pickedItem: PhotosPickerItem? = nil

    let settingsStore: any SettingsStoring
    let onApply: (String?, BlurStylePreference, Double, Double, Double) -> Void
    let onClose: () -> Void

    public init(
        conversation: Conversation,
        display: DisplaySetting,
        settingsStore: any SettingsStoring,
        onApply: @escaping (String?, BlurStylePreference, Double, Double, Double) -> Void,
        onClose: @escaping () -> Void
    ) {
        self._path = State(initialValue: conversation.overrideWallpaperPath)
        self._blurStyle = State(initialValue: conversation.overrideWallpaperBlurStyle ?? display.globalBackgroundBlurStyle)
        self._blurRadius = State(initialValue: conversation.overrideWallpaperBlur ?? display.globalBackgroundBlur)
        self._blurHeightFraction = State(initialValue: conversation.overrideWallpaperBlurHeightFraction ?? display.globalBackgroundBlurHeightFraction)
        self._dim = State(initialValue: conversation.overrideWallpaperDim ?? display.globalBackgroundDim)
        self.settingsStore = settingsStore
        self.onApply = onApply
        self.onClose = onClose
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                DomChatSheetHeader(title: "Per-Chat Wallpaper", subtitle: "Override global background for this conversation", onClose: onClose)

                ScrollView {
                    VStack(spacing: 14) {
                        HStack(spacing: 8) {
                            Text(path != nil ? "Active for this chat" : "Using global wallpaper")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.white.opacity(0.10), in: Capsule())
                            Spacer()
                            Button(path == nil ? "Choose" : "Change") { showPicker = true }
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Color.black, in: Capsule())
                                .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                                .buttonStyle(.plain)
                            if path != nil {
                                Button("Reset") { path = nil }
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.red)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(Color.red.opacity(0.16), in: Capsule())
                                    .buttonStyle(.plain)
                            }
                        }

                        // 140pt live dim & blur preview card
                        ZStack {
                            Color.black
                            if let previewPath = path ?? settingsStore.displaySetting.globalBackgroundPath {
                                DomChatLocalImageView(pathOrURL: previewPath, maxPixelDimension: 720, contentMode: .fill)
                                    .blur(radius: blurRadius * 0.35)
                            }
                            Color.black.opacity(dim)
                        }
                        .frame(height: 140)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))

                        DomChatSegmentedTabs(tabs: BlurStylePreference.allCases, selection: $blurStyle, label: { $0.displayName })

                        DomChatSlider(value: $blurRadius, in: 0...100, step: 2, label: "Background Blur", valueFormatter: { "\(Int($0)) pt" })
                        if blurStyle == .bottomFade {
                            DomChatSlider(value: $blurHeightFraction, in: 0.05...1.0, step: 0.05, label: "Blur Height Reach", valueFormatter: { "\(Int($0 * 100))%" })
                        }
                        DomChatSlider(value: $dim, in: 0...0.95, step: 0.05, label: "Background Dim", valueFormatter: { "\(Int($0 * 100))%" })
                    }
                    .padding(16)
                    .padding(.bottom, 76)
                }
                .domChatFadeEdges(topHeight: 12, bottomHeight: 24)
            }

            VStack(spacing: 0) {
                DomChatOpticalFadeChin(height: 20)
                Button {
                    onApply(path, blurStyle, blurRadius, blurHeightFraction, dim)
                    onClose()
                } label: {
                    Text("Apply to This Chat")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .background(Color.black)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .photosPicker(isPresented: $showPicker, selection: $pickedItem, matching: .images)
        .onChange(of: pickedItem) { _, item in
            Task {
                if let item, let data = try? await item.loadTransferable(type: Data.self),
                   let saved = settingsStore.saveLocalAssetImage(data: data, folder: "wallpapers", fileExtension: "jpg") {
                    path = saved
                }
            }
        }
    }
}

public struct StreamingAnimationSheet: View {
    let settingsStore: any SettingsStoring
    let onClose: () -> Void

    @State private var enabled: Bool
    @State private var continuous: Bool
    @State private var durationMs: Double
    @State private var opacity: Double

    public init(settingsStore: any SettingsStoring, onClose: @escaping () -> Void) {
        let d = settingsStore.displaySetting
        self.settingsStore = settingsStore
        self.onClose = onClose
        self._enabled = State(initialValue: d.enableStreamingFadeIn)
        self._continuous = State(initialValue: d.streamingContinuousFluid)
        self._durationMs = State(initialValue: Double(d.streamingFadeDurationMs))
        self._opacity = State(initialValue: d.streamingFadeOpacity)
    }

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Streaming Animation", subtitle: "Smooth fade-in & fluid stream parameters", onClose: onClose)
            ScrollView {
                VStack(spacing: 12) {
                    DomChatSettingsGroup {
                        DomChatSettingItem(title: "Smooth Fade-in Animation") {
                            DomChatGlassSwitch(isOn: $enabled)
                        }
                        DomChatSettingItem(title: "Continuous Fluid Stream", showDivider: false) {
                            DomChatGlassSwitch(isOn: $continuous)
                        }
                    }
                    DomChatSlider(value: $durationMs, in: 100...1000, step: 50, label: "Fade Duration", valueFormatter: { "\(Int($0)) ms" })
                    DomChatSlider(value: $opacity, in: 0...0.8, step: 0.05, label: "Starting Opacity", valueFormatter: { "\(Int($0 * 100))%" })
                }
                .padding(16)
            }

            Button {
                settingsStore.updateDisplaySetting { d in
                    d.enableStreamingFadeIn = enabled
                    d.streamingContinuousFluid = continuous
                    d.streamingFadeDurationMs = Int(durationMs.rounded())
                    d.streamingFadeOpacity = opacity
                }
                onClose()
            } label: {
                Text("Apply")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
            }
            .buttonStyle(.plain)
            .padding(16)
        }
        .background(Color.black.ignoresSafeArea())
    }
}

// MARK: - 5. PromptPresetsBottomSheet, LorebooksPickerSheet, ReasoningPickerSheet, PersonaPickerSheet, CharacterNotesSheet

private enum PromptPresetsSheetTab: String, CaseIterable, Identifiable {
    case presets = "Presets"
    case prompts = "Prompts"
    var id: String { rawValue }
}

public struct PromptPresetsBottomSheet: View {
    let settingsStore: any SettingsStoring
    let onManagePresets: () -> Void
    let onClose: () -> Void

    @State private var tab: PromptPresetsSheetTab = .presets

    private var activePreset: ChatPreset? {
        settingsStore.chatPresets.first { $0.id == settingsStore.displaySetting.activeChatPresetId }
    }

    public init(settingsStore: any SettingsStoring, onManagePresets: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.settingsStore = settingsStore
        self.onManagePresets = onManagePresets
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(
                title: "Prompt Presets",
                subtitle: "Active: \(activePreset?.name ?? "Default")",
                onClose: onClose
            ) {
                Button {
                    onClose()
                    onManagePresets()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Color.black, in: Circle())
                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
            }

            DomChatSegmentedTabs(
                tabs: PromptPresetsSheetTab.allCases,
                selection: $tab,
                height: 40,
                label: { t in
                    t == .prompts ? "Prompts (\(activePreset?.prompts.count ?? 0))" : "Presets"
                }
            )
            .padding(16)

            ScrollView {
                VStack(spacing: 10) {
                    if tab == .presets {
                        presetCard(id: nil, name: "Default", subtitle: "Standard character system prompt", isST: false)
                        ForEach(settingsStore.chatPresets) { preset in
                            presetCard(id: preset.id, name: preset.name, subtitle: "\(preset.prompts.count) blocks · \(preset.regexes.count) regexes", isST: preset.isImportedFromST)
                        }
                    } else {
                        if let active = activePreset, let pIdx = settingsStore.chatPresets.firstIndex(where: { $0.id == active.id }) {
                            DomChatSettingsGroup(title: "Prompt Blocks") {
                                ForEach(Array(active.prompts.enumerated()), id: \.element.id) { idx, block in
                                    DomChatSettingItem(
                                        title: block.name,
                                        subtitle: block.role.rawValue.uppercased(),
                                        showDivider: idx < active.prompts.count - 1
                                    ) {
                                        DomChatGlassSwitch(
                                            isOn: Binding(
                                                get: { settingsStore.chatPresets[pIdx].prompts[idx].enabled },
                                                set: { settingsStore.chatPresets[pIdx].prompts[idx].enabled = $0 }
                                            )
                                        )
                                    }
                                }
                            }
                        }

                        if let active = activePreset, !active.regexes.isEmpty, let pIdx = settingsStore.chatPresets.firstIndex(where: { $0.id == active.id }) {
                            DomChatSettingsGroup(title: "REGEX SCRIPTS (Preset)") {
                                ForEach(Array(active.regexes.enumerated()), id: \.element.id) { idx, rx in
                                    DomChatSettingItem(title: rx.scriptName, subtitle: "Preset", showDivider: idx < active.regexes.count - 1) {
                                        DomChatGlassSwitch(
                                            isOn: Binding(
                                                get: { settingsStore.chatPresets[pIdx].regexes[idx].enabled },
                                                set: { settingsStore.chatPresets[pIdx].regexes[idx].enabled = $0 }
                                            )
                                        )
                                    }
                                }
                            }
                        }

                        if !settingsStore.globalRegexes.isEmpty {
                            DomChatSettingsGroup(title: "REGEX SCRIPTS (Global)") {
                                ForEach(Array(settingsStore.globalRegexes.enumerated()), id: \.element.id) { idx, rx in
                                    DomChatSettingItem(title: rx.scriptName, subtitle: "Global", showDivider: idx < settingsStore.globalRegexes.count - 1) {
                                        DomChatGlassSwitch(
                                            isOn: Binding(
                                                get: { settingsStore.globalRegexes[idx].enabled },
                                                set: { settingsStore.globalRegexes[idx].enabled = $0 }
                                            )
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .domChatFadeEdges(topHeight: 12, bottomHeight: 40)
        }
        .background(Color.black.ignoresSafeArea())
    }

    private func presetCard(id: String?, name: String, subtitle: String, isST: Bool) -> some View {
        let selected = settingsStore.displaySetting.activeChatPresetId == id
        return Button {
            settingsStore.updateDisplaySetting { $0.activeChatPresetId = id }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        if isST {
                            Text("ST").font(.system(size: 9, weight: .bold)).foregroundStyle(.black)
                                .padding(.horizontal, 6).padding(.vertical, 2).background(Color.white, in: Capsule())
                        }
                    }
                    Text(subtitle).font(.caption).foregroundStyle(.white.opacity(0.60))
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(rgbHex: 0x34D399))
                }
            }
            .padding(14)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(selected ? DomChatTokens.specularBorderGradient : DomChatTokens.specularBorderSubtle, lineWidth: selected ? 1.0 : 0.5))
        }
        .buttonStyle(.plain)
    }
}

public struct PersonaPickerBottomSheet: View {
    let settingsStore: any SettingsStoring
    let onOpenPersonas: () -> Void
    let onClose: () -> Void

    @State private var searchQuery = ""
    @State private var personaToDelete: UserPersona? = nil

    private var filtered: [UserPersona] {
        let q = searchQuery.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return settingsStore.personas }
        return settingsStore.personas.filter {
            $0.name.lowercased().contains(q)
                || $0.pronouns.lowercased().contains(q)
                || $0.description.lowercased().contains(q)
        }
    }

    public init(settingsStore: any SettingsStoring, onOpenPersonas: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.settingsStore = settingsStore
        self.onOpenPersonas = onOpenPersonas
        self.onClose = onClose
    }

    public var body: some View {
        let activeId = settingsStore.displaySetting.activePersonaId ?? settingsStore.personas.first?.id
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Select Persona", subtitle: "Active identity for {{user}}", onClose: onClose) {
                Button {
                    onClose()
                    onOpenPersonas()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(Color.black, in: Circle())
                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
            }

            DomChatSearchBar(text: $searchQuery, placeholder: "Search personas...")
                .padding(16)

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(filtered) { p in
                        let active = activeId == p.id
                        Button {
                            guard !active else { return }
                            let oldName = settingsStore.personas.first(where: { $0.id == activeId })?.name ?? "Default"
                            settingsStore.updateDisplaySetting { $0.activePersonaId = p.id }
                            DomChatToastCenter.shared.show("Switched persona from \(oldName) to \(p.name.isEmpty ? "Default" : p.name)", style: .info)
                            onClose()
                        } label: {
                            HStack(spacing: 12) {
                                DomChatAvatarView(source: p.avatar, fallbackName: p.name, size: 42)
                                    .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(p.name).font(.subheadline.weight(.bold)).foregroundStyle(.white)
                                        if !p.pronouns.isEmpty {
                                            Text(p.pronouns).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.50))
                                        }
                                        if active {
                                            Text("ACTIVE")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.black, in: RoundedRectangle(cornerRadius: 6))
                                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DomChatTokens.specularBorderGradient, lineWidth: 0.6))
                                                .transition(.scale(scale: 0.80).combined(with: .opacity))
                                        }
                                    }
                                    if !p.description.isEmpty {
                                        Text(p.description).font(.caption).foregroundStyle(.white.opacity(0.62)).lineLimit(2)
                                    }
                                }
                                Spacer(minLength: 6)
                                if active {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 24, height: 24)
                                } else if settingsStore.personas.count > 1 && !p.isDefault {
                                    Button {
                                        personaToDelete = p
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.caption)
                                            .foregroundStyle(.white.opacity(0.45))
                                            .frame(width: 24, height: 24)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(14)
                            .background(Color.black, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(active ? DomChatTokens.specularBorderGradient : DomChatTokens.specularBorderSubtle, lineWidth: active ? 1.0 : 0.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .animation(.spring(response: 0.30, dampingFraction: 0.80), value: activeId)
            }
            .domChatFadeEdges(topHeight: 16, bottomHeight: 72)
        }
        .background(Color.black.ignoresSafeArea())
        .domChatDestructiveConfirm(
            isPresented: Binding(
                get: { personaToDelete != nil },
                set: { if !$0 { personaToDelete = nil } }
            ),
            title: personaToDelete.map { "Delete \($0.name)?" } ?? "Delete Persona?",
            message: "This persona will be permanently removed from your identity list.",
            confirmLabel: "Delete"
        ) {
            guard let target = personaToDelete else { return }
            settingsStore.personas.removeAll { $0.id == target.id }
            if settingsStore.displaySetting.activePersonaId == target.id {
                let fallback = settingsStore.personas.first?.id
                settingsStore.updateDisplaySetting { $0.activePersonaId = fallback }
            }
            personaToDelete = nil
        }
    }
}

public struct LorebooksPickerSheet: View {
    let settingsStore: any SettingsStoring
    let assistant: AssistantProfile
    let onOpenLorebook: ((UUID) -> Void)?
    let onClose: () -> Void

    @State private var searchQuery = ""

    public init(settingsStore: any SettingsStoring, assistant: AssistantProfile, onOpenLorebook: ((UUID) -> Void)?, onClose: @escaping () -> Void) {
        self.settingsStore = settingsStore
        self.assistant = assistant
        self.onOpenLorebook = onOpenLorebook
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Lorebooks", subtitle: "Toggle attached world info books", onClose: onClose)
            DomChatSearchBar(text: $searchQuery, placeholder: "Search lorebooks...")
                .padding(16)

            ScrollView {
                VStack(spacing: 10) {
                    let q = searchQuery.trimmingCharacters(in: .whitespaces).lowercased()
                    ForEach(settingsStore.lorebooks.filter { q.isEmpty || $0.name.lowercased().contains(q) }) { lb in
                        HStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                                .frame(width: 40, height: 56)
                                .overlay {
                                    Text(String(lb.name.prefix(2)).uppercased())
                                        .font(.caption.bold())
                                        .foregroundStyle(.white.opacity(0.75))
                                }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(lb.name).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                                Text("\(lb.entries.count) entries").font(.caption).foregroundStyle(.white.opacity(0.58))
                            }
                            Spacer()
                            DomChatGlassSwitch(
                                isOn: Binding(
                                    get: { settingsStore.assistants.first(where: { $0.id == assistant.id })?.enabledLorebookIds.contains(lb.id) ?? false },
                                    set: { val in
                                        if let idx = settingsStore.assistants.firstIndex(where: { $0.id == assistant.id }) {
                                            if val { settingsStore.assistants[idx].enabledLorebookIds.insert(lb.id) }
                                            else { settingsStore.assistants[idx].enabledLorebookIds.remove(lb.id) }
                                        }
                                    }
                                )
                            )
                        }
                        .padding(12)
                        .background(Color.black, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                        .onTapGesture {
                            onClose()
                            onOpenLorebook?(lb.id)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .domChatFadeEdges(topHeight: 16, bottomHeight: 40)
        }
        .background(Color.black.ignoresSafeArea())
    }
}

public struct ReasoningPickerSheet: View {
    let settingsStore: any SettingsStoring
    let assistant: AssistantProfile
    let onClose: () -> Void

    private let options: [(title: String, subtitle: String, tokens: Int?)] = [
        ("Off", "Disable extended thinking tokens", 0),
        ("Auto", "Let the model decide reasoning depth", nil),
        ("Light", "1,024 thinking tokens", 1024),
        ("Medium", "16,000 thinking tokens", 16_000),
        ("Heavy", "32,000 thinking tokens", 32_000),
        ("Max", "64,000 thinking tokens", 64_000),
    ]

    public init(settingsStore: any SettingsStoring, assistant: AssistantProfile, onClose: @escaping () -> Void) {
        self.settingsStore = settingsStore
        self.assistant = assistant
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Thinking Budget", subtitle: "Configure model reasoning depth", onClose: onClose)
            ScrollView {
                VStack(spacing: 10) {
                    let current = settingsStore.assistants.first(where: { $0.id == assistant.id })?.thinkingBudgetTokens
                    ForEach(options, id: \.title) { opt in
                        let selected = current == opt.tokens
                        Button {
                            if let idx = settingsStore.assistants.firstIndex(where: { $0.id == assistant.id }) {
                                settingsStore.assistants[idx].thinkingBudgetTokens = opt.tokens
                            }
                            onClose()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(opt.title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                                    Text(opt.subtitle).font(.caption).foregroundStyle(.white.opacity(0.60))
                                }
                                Spacer()
                                if selected {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(rgbHex: 0x34D399))
                                }
                            }
                            .padding(14)
                            .background(Color.black, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(selected ? DomChatTokens.specularBorderGradient : DomChatTokens.specularBorderSubtle, lineWidth: selected ? 1.0 : 0.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .domChatFadeEdges(topHeight: 16, bottomHeight: 40)
        }
        .background(Color.black.ignoresSafeArea())
    }
}

public struct CharacterNotesBottomSheet: View {
    let assistant: AssistantProfile
    let onClose: () -> Void
    @Environment(\.domChatPalette) private var palette
    @State private var htmlHeight: CGFloat = 160

    public init(assistant: AssistantProfile, onClose: @escaping () -> Void) {
        self.assistant = assistant
        self.onClose = onClose
    }

    public var body: some View {
        let notes = (assistant.creatorNotes ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let creatorLabel = (assistant.creator?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "Community"
        let versionLabel = (assistant.characterVersion?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "1.0"
        VStack(spacing: 0) {
            DomChatSheetHeader(
                title: assistant.effectiveDisplayName,
                subtitle: "By \(creatorLabel) · v\(versionLabel)",
                onClose: onClose
            )

            ScrollView {
                if notes.isEmpty {
                    DomChatEmptyStateCard(
                        icon: "doc.plaintext",
                        title: "No Creator Notes",
                        message: "This character card does not include creator guidance or bio notes."
                    )
                    .padding(20)
                } else if HtmlBlockDetector.containsRenderableHtml(notes) {
                    HtmlCardWebView(
                        htmlContent: notes,
                        isDark: palette.isDark,
                        measuredHeight: $htmlHeight
                    )
                    .frame(height: htmlHeight)
                    .padding(18)
                } else {
                    RoleplayRichTextView(text: notes, display: DisplaySetting(), palette: palette)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                }
            }
            .frame(maxHeight: 520)
            .domChatFadeEdges(topHeight: 16, bottomHeight: 40)
        }
        .background(palette.background.ignoresSafeArea())
    }
}

// MARK: - 6. ChatMessageActionsSheet (MoreHoriz) + Copy Sheet + Zoom Viewer + Export Sheet

public struct ChatMessageActionsSheet: View {
    let message: ChatMessage
    let isSpeaking: Bool
    let onSelectiveCopy: () -> Void
    let onWebViewPreview: (() -> Void)?
    let onToggleTTS: () -> Void
    let onFork: () -> Void
    let onRequestDelete: () -> Void
    let onClose: () -> Void

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme

    public init(
        message: ChatMessage,
        isSpeaking: Bool,
        onSelectiveCopy: @escaping () -> Void,
        onWebViewPreview: (() -> Void)? = nil,
        onToggleTTS: @escaping () -> Void,
        onFork: @escaping () -> Void,
        onRequestDelete: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.message = message
        self.isSpeaking = isSpeaking
        self.onSelectiveCopy = onSelectiveCopy
        self.onWebViewPreview = onWebViewPreview
        self.onToggleTTS = onToggleTTS
        self.onFork = onFork
        self.onRequestDelete = onRequestDelete
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 10) {
            DomChatSheetDragHandle()

            row("Select & Copy", icon: "text.viewfinder", tint: palette.onSurface) {
                onClose()
                onSelectiveCopy()
            }
            if let onWebViewPreview {
                row("Render with WebView", icon: "safari", tint: palette.onSurface) {
                    onClose()
                    onWebViewPreview()
                }
            }
            if message.role == .assistant {
                row(isSpeaking ? "Stop TTS" : "TTS", icon: isSpeaking ? "stop.circle.fill" : "speaker.wave.2.fill", tint: palette.onSurface) {
                    onClose()
                    onToggleTTS()
                }
            }
            row("Create Fork", icon: "tuningfork", tint: palette.onSurface) {
                onClose()
                onFork()
            }

            Rectangle().fill(palette.outlineVariant.opacity(0.6)).frame(height: 0.5).padding(.vertical, 4)

            // Solid #E53935 red Delete button with white text matching Android
            Button {
                onClose()
                onRequestDelete()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "trash.fill").font(.system(size: 16)).foregroundStyle(.white).frame(width: 24)
                    Text("Delete Message").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    Spacer()
                }
                .padding(14)
                .background(Color(rgbHex: 0xE53935), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)

            VStack(spacing: 2) {
                Text(message.createdAt.formatted(date: .abbreviated, time: .shortened))
                if let model = message.modelDisplayName {
                    Text(model)
                }
            }
            .font(.caption2)
            .foregroundStyle(palette.onSurfaceVariant)
            .padding(.top, 10)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 18)
        .background(palette.background.ignoresSafeArea())
    }

    private func row(_ title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        let dark = colorScheme == .dark
        return Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 16)).foregroundStyle(tint).frame(width: 24)
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(tint)
                Spacer()
            }
            .padding(14)
            .background(dark ? palette.surfaceContainer : palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }
}

public struct ChatMessageCopySheet: View {
    let text: String
    let onClose: () -> Void
    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme

    public init(text: String, onClose: @escaping () -> Void) {
        self.text = text
        self.onClose = onClose
    }

    public var body: some View {
        let dark = colorScheme == .dark
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Select & Copy", subtitle: "Long-press to select text or copy all", onClose: onClose) {
                Button("Copy All") {
                    UIPasteboard.general.string = text
                    DomChatToastCenter.shared.show("Copied full message", style: .success)
                    onClose()
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(palette.onPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(palette.primary, in: Capsule())
                .buttonStyle(.plain)
            }

            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "doc.text")
                        .font(.title2)
                        .foregroundStyle(palette.onSurfaceVariant.opacity(0.6))
                    Text("No text to copy")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.onSurfaceVariant)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView {
                    Text(text)
                        .font(.body)
                        .foregroundStyle(palette.onSurface)
                        .lineSpacing(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .textSelection(.enabled)
                        .background(dark ? palette.surfaceContainer : palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.5)
                        )
                        .padding(16)
                }
                .domChatFadeEdges(topHeight: 16, bottomHeight: 24)
            }
        }
        .background(palette.background.ignoresSafeArea())
    }
}

public struct ZoomableImageSheet: View {
    let path: String
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    public init(path: String) {
        self.path = path
    }

    public var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            DomChatLocalImageView(pathOrURL: path, maxPixelDimension: 1800, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .scaleEffect(scale)
                .offset(offset)
                .gesture(
                    SimultaneousGesture(
                        MagnificationGesture()
                            .onChanged { val in scale = max(1, min(5, lastScale * val)) }
                            .onEnded { _ in
                                lastScale = scale
                                if scale <= 1.05 { offset = .zero; lastOffset = .zero }
                            },
                        DragGesture()
                            .onChanged { val in
                                guard scale > 1.05 else { return }
                                offset = CGSize(width: lastOffset.width + val.translation.width, height: lastOffset.height + val.translation.height)
                            }
                            .onEnded { _ in lastOffset = offset }
                    )
                )
                .onTapGesture(count: 2) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                        if scale > 1.2 {
                            scale = 1.0; lastScale = 1.0; offset = .zero; lastOffset = .zero
                        } else {
                            scale = 2.2; lastScale = 2.2
                        }
                    }
                }

            HStack(spacing: 10) {
                if !path.hasPrefix("http"), let ui = UIImage(contentsOfFile: path) {
                    Button {
                        UIImageWriteToSavedPhotosAlbum(ui, nil, nil, nil)
                        DomChatToastCenter.shared.show("Saved image to Photos", style: .success)
                    } label: {
                        Image(systemName: "arrow.down.to.line")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Color.black.opacity(0.65), in: Circle())
                            .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(Color.black.opacity(0.65), in: Circle())
                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                }
                .buttonStyle(.plain)
            }
            .padding(18)
        }
    }
}

public struct ChatExportSheet: View {
    let conversation: Conversation
    let chatService: any ChatServiceProtocol
    @State private var format: ChatExportFormat = .markdown
    @State private var includeReasoning = true
    @State private var includeToolCalls = false
    @State private var includeTroubleshooting = false
    @Environment(\.domChatPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    public init(conversation: Conversation, chatService: any ChatServiceProtocol) {
        self.conversation = conversation
        self.chatService = chatService
    }

    private var exportPayload: String {
        var base = chatService.exportConversation(conversation, format: format)
        if format != .json && includeTroubleshooting {
            let meta = "\n\n---\nMessages: \(conversation.messageNodes.count) · Fork: \(conversation.isFork)"
            base += meta
        }
        return base
    }

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Export Chat", subtitle: conversation.title.isEmpty ? "Conversation" : conversation.title, onClose: { dismiss() })
            ScrollView {
                VStack(spacing: 14) {
                    DomChatSegmentedTabs(tabs: ChatExportFormat.allCases, selection: $format, label: { $0.displayName })

                    DomChatSettingsGroup(title: "Export Options") {
                        DomChatSettingItem(title: "Include reasoning", subtitle: "Keep thinking blocks in output") {
                            DomChatGlassSwitch(isOn: $includeReasoning)
                        }
                        DomChatSettingItem(title: "Include tool calls", subtitle: "Include call arguments & results") {
                            DomChatGlassSwitch(isOn: $includeToolCalls)
                        }
                        DomChatSettingItem(title: "Troubleshooting details", subtitle: "Append counts & metadata", showDivider: false) {
                            DomChatGlassSwitch(isOn: $includeTroubleshooting)
                        }
                    }

                    HStack(spacing: 10) {
                        Button {
                            UIPasteboard.general.string = exportPayload
                            DomChatToastCenter.shared.show("Copied export to clipboard", style: .success)
                        } label: {
                            Label("Copy", systemImage: "doc.on.doc")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.onSurface)
                                .frame(maxWidth: .infinity).frame(height: 46)
                                .background(palette.surfaceContainerHigh, in: Capsule())
                        }
                        .buttonStyle(.plain)

                        ShareLink(item: exportPayload, preview: SharePreview("domchat_export.\(format == .json ? "json" : (format == .markdown ? "md" : "txt"))")) {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(palette.onPrimary)
                                .frame(maxWidth: .infinity).frame(height: 46)
                                .background(palette.primary, in: Capsule())
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(palette.background.ignoresSafeArea())
    }
}

public struct ChatInfoBottomSheet: View {
    let conversation: Conversation
    let assistant: AssistantProfile
    let modelName: String
    let onClose: () -> Void
    @Environment(\.domChatPalette) private var palette

    public init(conversation: Conversation, assistant: AssistantProfile, modelName: String, onClose: @escaping () -> Void) {
        self.conversation = conversation
        self.assistant = assistant
        self.modelName = modelName
        self.onClose = onClose
    }

    public var body: some View {
        let messages = conversation.currentMessages
        let wordCount = messages.reduce(0) { $0 + $1.plainText.split(whereSeparator: \.isWhitespace).count }
        let charCount = messages.reduce(0) { $0 + $1.plainText.count }
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Chat Info", subtitle: conversation.title.isEmpty ? assistant.effectiveDisplayName : conversation.title, onClose: onClose)
            ScrollView {
                DomChatSettingsGroup(title: "Overview") {
                    DomChatSettingItem(title: "Character", subtitle: assistant.effectiveDisplayName, showDivider: false)
                    DomChatSettingItem(title: "Model", subtitle: modelName, showDivider: false)
                    DomChatSettingItem(title: "Messages", subtitle: "\(messages.count) visible · \(conversation.messageNodes.count) turns", showDivider: false)
                    DomChatSettingItem(title: "Volume", subtitle: "\(wordCount.formatted()) words · \(charCount.formatted()) chars", showDivider: false)
                    DomChatSettingItem(title: "Branch", subtitle: conversation.isFork ? "Forked branch" : "Primary thread", showDivider: false)
                    DomChatSettingItem(title: "Created", subtitle: conversation.createdAt.formatted(date: .abbreviated, time: .shortened), showDivider: false)
                    DomChatSettingItem(title: "Updated", subtitle: conversation.updatedAt.formatted(date: .abbreviated, time: .shortened), showDivider: false)
                }
                .padding(16)
            }
        }
        .background(palette.background.ignoresSafeArea())
    }
}

public struct WebViewMessagePreviewSheet: View {
    let html: String
    let isDark: Bool
    let onClose: () -> Void
    @State private var measuredHeight: CGFloat = 420

    public init(html: String, isDark: Bool, onClose: @escaping () -> Void) {
        self.html = html
        self.isDark = isDark
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "WebView Preview", subtitle: "Sandboxed HTML / CSS render", onClose: onClose)
            ScrollView {
                HtmlCardWebView(htmlContent: html, isDark: isDark, maxInlineHeight: 4000, measuredHeight: $measuredHeight)
                    .frame(minHeight: 420, maxHeight: max(420, measuredHeight))
                    .padding(12)
            }
        }
        .background(Color.black.ignoresSafeArea())
    }
}
