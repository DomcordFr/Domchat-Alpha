import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import DomChatContracts
import DomChatDesignSystem

public struct ChatScreen: View {
    private let settingsStore: any SettingsStoring
    private let chatService: any ChatServiceProtocol
    private let haptics: any HapticPerforming
    private let palette: DomChatThemePalette
    private let onOpenDrawer: () -> Void
    private let onOpenPresets: () -> Void
    private let onOpenAssistantPicker: () -> Void

    @State private var inputText: String = ""
    @State private var pendingAttachments: [ChatMessagePart] = []
    @State private var showPlusMenu: Bool = false
    @State private var showPhotoPicker: Bool = false
    @State private var showDocPicker: Bool = false
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var showContextSheet: Bool = false
    @State private var activeStyleMode: TextStyleQuickMode = .plain
    @State private var editingNode: MessageNode? = nil
    @State private var editDraftText: String = ""

    public init(
        settingsStore: any SettingsStoring,
        chatService: any ChatServiceProtocol,
        haptics: any HapticPerforming,
        palette: DomChatThemePalette,
        onOpenDrawer: @escaping () -> Void,
        onOpenPresets: @escaping () -> Void,
        onOpenAssistantPicker: @escaping () -> Void
    ) {
        self.settingsStore = settingsStore
        self.chatService = chatService
        self.haptics = haptics
        self.palette = palette
        self.onOpenDrawer = onOpenDrawer
        self.onOpenPresets = onOpenPresets
        self.onOpenAssistantPicker = onOpenAssistantPicker
    }

    private var display: DisplaySetting { settingsStore.displaySetting }
    private var activeAssistant: AssistantProfile {
        settingsStore.activeAssistant(for: chatService.activeConversation)
    }
    private var contextBreakdown: ContextUsageBreakdown {
        chatService.currentContextBreakdown
    }

    public var body: some View {
        ZStack(alignment: .top) {
            // 1. Background Wallpaper or OLED/Theme Surface
            palette.background.ignoresSafeArea()

            // 2. Chat Messages Stream or Empty State
            VStack(spacing: 0) {
                Color.clear.frame(height: 60)

                if chatService.activeConversation.messageNodes.isEmpty {
                    emptyChatState
                } else {
                    messageScrollList
                }

                // Composer sits safely below messages
                composerBar
            }

            // 3. Floating Top Toolbar
            topToolbar
        }
        .sheet(isPresented: $showContextSheet) {
            ContextDetailsSheet(
                breakdown: contextBreakdown,
                modelName: settingsStore.activeModel()?.model.displayName ?? "No Model Selected",
                display: display,
                palette: palette
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showPlusMenu) {
            composerPlusSheet
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhotoItems, matching: .images)
        .onChange(of: selectedPhotoItems) { _, items in
            Task {
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let path = saveAttachmentTempFile(data: data, ext: "jpg") {
                        pendingAttachments.append(.image(id: UUID(), localPathOrURL: path, mimeType: "image/jpeg"))
                    }
                }
                selectedPhotoItems = []
            }
        }
        .fileImporter(
            isPresented: $showDocPicker,
            allowedContentTypes: [.plainText, .pdf, .json, .data],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                for url in urls {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: url),
                       let saved = saveAttachmentTempFile(data: data, ext: url.pathExtension.isEmpty ? "bin" : url.pathExtension) {
                        pendingAttachments.append(.document(
                            id: UUID(),
                            localPath: saved,
                            fileName: url.lastPathComponent,
                            mimeType: "application/octet-stream"
                        ))
                    }
                }
            }
        }
        .alert("Edit Message", isPresented: Binding(
            get: { editingNode != nil },
            set: { if !$0 { editingNode = nil } }
        )) {
            TextField("Message", text: $editDraftText, axis: .vertical)
            Button("Cancel", role: .cancel) { editingNode = nil }
            Button("Save") {
                if let node = editingNode {
                    Task { await chatService.editMessage(nodeId: node.id, newText: editDraftText) }
                }
                editingNode = nil
            }
        }
    }

    // MARK: - Top Toolbar

    private var topToolbar: some View {
        AdaptiveGlassContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    onOpenDrawer()
                } label: {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(palette.onSurface)
                        .frame(width: 44, height: 44)
                        .adaptiveGlassSurface(in: Circle(), display: display, interactive: true)
                }

                Button {
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    onOpenAssistantPicker()
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(palette.primary.opacity(0.22))
                            .frame(width: 24, height: 24)
                            .overlay {
                                Text(String(activeAssistant.effectiveChatName.prefix(1)).uppercased())
                                    .font(.caption2.bold())
                                    .foregroundStyle(palette.onSurface)
                            }
                        Text(activeAssistant.effectiveChatName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.onSurface)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(palette.onSurfaceVariant)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .adaptiveGlassSurface(in: Capsule(), display: display, interactive: true)
                }

                Spacer()

                // Context Circle Progress Ring
                Button {
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    showContextSheet = true
                } label: {
                    ZStack {
                        Circle()
                            .stroke(palette.onSurface.opacity(0.15), lineWidth: 3)
                        Circle()
                            .trim(from: 0, to: CGFloat(contextBreakdown.utilizationFraction))
                            .stroke(
                                contextRingColor(for: contextBreakdown.utilizationFraction),
                                style: StrokeStyle(lineWidth: 3, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                        Text("\(Int(contextBreakdown.utilizationFraction * 100))")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(palette.onSurface)
                    }
                    .frame(width: 38, height: 38)
                    .padding(3)
                    .adaptiveGlassSurface(in: Circle(), display: display, interactive: true)
                }

                // New Chat Button
                Button {
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    Task {
                        _ = await chatService.createNewConversation(assistantId: DomChatDefaults.defaultAssistantID)
                    }
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(palette.onSurface)
                        .frame(width: 44, height: 44)
                        .adaptiveGlassSurface(in: Circle(), display: display, interactive: true)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
    }

    // MARK: - Empty Chat State

    private var emptyChatState: some View {
        ScrollView {
            VStack(spacing: 18) {
                Spacer(minLength: 48)

                VStack(spacing: 12) {
                    Circle()
                        .fill(palette.primary.opacity(0.20))
                        .frame(width: 72, height: 72)
                        .overlay {
                            Text(String(activeAssistant.effectiveChatName.prefix(1)).uppercased())
                                .font(.title.bold())
                                .foregroundStyle(palette.onSurface)
                        }
                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderGradient, lineWidth: 0.75))

                    Text(activeAssistant.effectiveChatName)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(palette.onSurface)

                    Text(activeAssistant.isDefault
                         ? "Ready to help — ask anything, brainstorm, or switch characters anytime."
                         : (activeAssistant.scenario?.isEmpty == false ? activeAssistant.scenario! : "Tap below to begin your story."))
                        .font(.subheadline)
                        .foregroundStyle(palette.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity)
                .adaptiveGlassSurface(
                    in: RoundedRectangle(cornerRadius: DomChatTokens.cardRadius),
                    display: display
                )

                HStack(spacing: 10) {
                    starterChip("Presets & Regex", icon: "slider.horizontal.3") {
                        onOpenPresets()
                    }
                    starterChip("Switch Character", icon: "person.2") {
                        onOpenAssistantPicker()
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func starterChip(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            haptics.perform(.pop, enabled: display.enableUIHaptics)
            action()
        } label: {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.onSurface)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .adaptiveGlassSurface(in: Capsule(), display: display, interactive: true)
        }
    }

    // MARK: - Message List

    private var messageScrollList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 14) {
                    ForEach(chatService.activeConversation.messageNodes) { node in
                        MessageNodeBubbleView(
                            node: node,
                            assistantName: activeAssistant.effectiveChatName,
                            display: display,
                            palette: palette,
                            onRegenerate: {
                                Task { await chatService.regenerateLastResponse() }
                            },
                            onSwitchBranch: { delta in
                                Task { await chatService.switchVersion(nodeId: node.id, delta: delta) }
                            },
                            onFork: {
                                Task { _ = await chatService.forkConversation(upToMessageId: node.currentMessage.id) }
                            },
                            onEdit: {
                                editDraftText = node.currentMessage.plainText
                                editingNode = node
                            },
                            onDelete: {
                                Task { await chatService.deleteMessage(nodeId: node.id) }
                            },
                            onCopy: {
                                UIPasteboard.general.string = node.currentMessage.plainText
                                haptics.perform(.pop, enabled: display.enableUIHaptics)
                            }
                        )
                        .id(node.id)
                    }
                    Color.clear.frame(height: 8).id("bottom_anchor")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .adaptiveScrollEdgeDissolve(edgeMaskHeight: 20)
            .onChange(of: chatService.activeConversation.messageNodes.count) { _, _ in
                withAnimation(.easeOut(duration: 0.25)) {
                    proxy.scrollTo("bottom_anchor", anchor: .bottom)
                }
            }
        }
    }

    // MARK: - Floating Glass Composer

    private var composerBar: some View {
        VStack(spacing: 8) {
            if !pendingAttachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(pendingAttachments) { part in
                            ZStack(alignment: .topTrailing) {
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(palette.surfaceContainer)
                                    .frame(width: 58, height: 58)
                                    .overlay {
                                        switch part {
                                        case .image:
                                            Image(systemName: "photo")
                                                .foregroundStyle(palette.onSurface)
                                        case .document(_, _, let name, _):
                                            Text(name)
                                                .font(.system(size: 9))
                                                .lineLimit(2)
                                                .padding(4)
                                                .foregroundStyle(palette.onSurface)
                                        default:
                                            Image(systemName: "paperclip")
                                                .foregroundStyle(palette.onSurface)
                                        }
                                    }
                                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))

                                Button {
                                    pendingAttachments.removeAll { $0.id == part.id }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption)
                                        .foregroundStyle(.white, .black)
                                }
                                .offset(x: 4, y: -4)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                }
            }

            AdaptiveGlassContainer(spacing: 8) {
                HStack(alignment: .bottom, spacing: 8) {
                    // Left + Icon: Liquid Glass border in Liquid Glass, subtle Settings border in OLED
                    Button {
                        haptics.perform(.pop, enabled: display.enableUIHaptics)
                        showPlusMenu = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(palette.onSurface)
                            .frame(width: 44, height: 44)
                            .adaptiveGlassSurface(
                                in: Circle(),
                                display: display,
                                interactive: true,
                                subtleBorder: display.uiSurfaceTier == .oled
                            )
                    }

                    // Input Capsule
                    HStack(alignment: .bottom, spacing: 8) {
                        TextField("Message \(activeAssistant.effectiveChatName)...", text: $inputText, axis: .vertical)
                            .font(.body)
                            .foregroundStyle(palette.onSurface)
                            .tint(palette.primary)
                            .lineLimit(1...5)
                            .padding(.leading, 14)
                            .padding(.vertical, 10)

                        Button {
                            if chatService.isGenerating {
                                haptics.perform(.thud, enabled: display.enableUIHaptics)
                                chatService.stopGeneration()
                            } else {
                                let textToSend = inputText
                                let atts = pendingAttachments
                                inputText = ""
                                pendingAttachments = []
                                haptics.perform(.pop, enabled: display.enableUIHaptics)
                                Task { await chatService.sendUserMessage(textToSend, attachments: atts) }
                            }
                        } label: {
                            Image(systemName: chatService.isGenerating ? "stop.fill" : "arrow.up")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(chatService.isGenerating ? .white : palette.onPrimary)
                                .frame(width: 34, height: 34)
                                .background(
                                    Circle().fill(chatService.isGenerating ? Color.red : palette.primary)
                                )
                        }
                        .disabled(!chatService.isGenerating && inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && pendingAttachments.isEmpty)
                        .padding(5)
                    }
                    .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 24), display: display, interactive: true)
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
    }

    // MARK: - Composer + Menu Sheet (incl. Plain Text Styling Option)

    private var composerPlusSheet: some View {
        NavigationStack {
            List {
                Section("Attach") {
                    Button {
                        showPlusMenu = false
                        showPhotoPicker = true
                    } label: {
                        Label("Photos Library", systemImage: "photo.on.rectangle")
                    }
                    Button {
                        showPlusMenu = false
                        showDocPicker = true
                    } label: {
                        Label("Documents & Files", systemImage: "doc")
                    }
                }

                Section("Text Styling") {
                    Picker("Wrap Insertion Style", selection: $activeStyleMode) {
                        ForEach(TextStyleQuickMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.inline)

                    Button {
                        if activeStyleMode != .plain {
                            inputText = "\(activeStyleMode.prefix)\(inputText)\(activeStyleMode.suffix)"
                        }
                        showPlusMenu = false
                    } label: {
                        Label("Apply \(activeStyleMode.title) to Input", systemImage: "textformat")
                    }
                }

                Section("Prompts & Regex") {
                    Button {
                        showPlusMenu = false
                        onOpenPresets()
                    } label: {
                        Label("Prompt Presets & Regex Scripts", systemImage: "slider.horizontal.3")
                    }
                }
            }
            .navigationTitle("Composer Tools")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func contextRingColor(for fraction: Double) -> Color {
        if fraction >= 0.85 { return .red }
        if fraction >= 0.65 { return .orange }
        return palette.primary
    }

    private func saveAttachmentTempFile(data: Data, ext: String) -> String? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("DomChatAttachments", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(UUID().uuidString).\(ext)")
        do {
            try data.write(to: url)
            return url.path
        } catch {
            return nil
        }
    }
}

// MARK: - Message Bubble View

private struct MessageNodeBubbleView: View {
    let node: MessageNode
    let assistantName: String
    let display: DisplaySetting
    let palette: DomChatThemePalette
    let onRegenerate: () -> Void
    let onSwitchBranch: (Int) -> Void
    let onFork: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onCopy: () -> Void

    @State private var showReasoning = false
    @State private var webViewHeight: CGFloat = 120

    private var message: ChatMessage { node.currentMessage }
    private var isUser: Bool { message.role == .user }

    var body: some View {
        VStack(alignment: isUser ? .trailing : .leading, spacing: 6) {
            if !isUser && display.showModelName {
                HStack(spacing: 6) {
                    Text(assistantName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.onSurfaceVariant)
                    if let modelName = message.modelDisplayName {
                        Text("· \(modelName)")
                            .font(.caption2)
                            .foregroundStyle(palette.onSurfaceVariant.opacity(0.75))
                    }
                }
                .padding(.horizontal, 4)
            }

            if let reasoning = message.reasoningText {
                DisclosureGroup(isExpanded: $showReasoning) {
                    Text(reasoning)
                        .font(.caption)
                        .foregroundStyle(palette.onSurfaceVariant)
                        .padding(.top, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    Label("Thinking Process", systemImage: "brain")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(palette.primary)
                }
                .padding(10)
                .adaptiveGlassSurface(
                    in: RoundedRectangle(cornerRadius: 14),
                    kind: .chatBubble,
                    display: display
                )
            }

            let text = message.plainText
            if !text.isEmpty {
                let useBubble = isUser || display.showAssistantBubbles
                Group {
                    if !isUser && HtmlBlockDetector.containsRenderableHtml(text) {
                        HtmlCardWebView(htmlContent: text, measuredHeight: $webViewHeight)
                            .frame(height: webViewHeight)
                    } else {
                        RoleplayRichTextView(text: text, display: display, palette: palette, isUser: isUser)
                    }
                }
                .padding(.horizontal, useBubble ? 14 : 2)
                .padding(.vertical, useBubble ? 10 : 2)
                .modifier(ConditionalBubbleSurface(enabled: useBubble, display: display))
            }

            // Action Strip (Branch Switcher + Copy + Edit + Delete + Fork + Regenerate)
            HStack(spacing: 12) {
                if node.messages.count > 1 {
                    HStack(spacing: 6) {
                        Button { onSwitchBranch(-1) } label: {
                            Image(systemName: "chevron.left").font(.caption2)
                        }
                        Text("\(node.selectIndex + 1)/\(node.messages.count)")
                            .font(.caption2.monospacedDigit())
                        Button { onSwitchBranch(1) } label: {
                            Image(systemName: "chevron.right").font(.caption2)
                        }
                    }
                    .foregroundStyle(palette.onSurfaceVariant)
                }

                Button(action: onCopy) {
                    Image(systemName: "doc.on.doc").font(.caption)
                }
                Button(action: onEdit) {
                    Image(systemName: "pencil").font(.caption)
                }
                Button(action: onDelete) {
                    Image(systemName: "trash").font(.caption)
                }
                Button(action: onFork) {
                    Image(systemName: "tuningfork").font(.caption)
                }
                if !isUser {
                    Button(action: onRegenerate) {
                        Image(systemName: "arrow.clockwise").font(.caption)
                    }
                }
                if display.showTokenUsage, let usage = message.usage {
                    Text("\(usage.completionTokens) tok")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(palette.onSurfaceVariant.opacity(0.75))
                }
            }
            .foregroundStyle(palette.onSurfaceVariant)
            .padding(.horizontal, 4)
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
    }
}

private struct ConditionalBubbleSurface: ViewModifier {
    let enabled: Bool
    let display: DisplaySetting

    func body(content: Content) -> some View {
        if enabled {
            content.adaptiveGlassSurface(
                in: RoundedRectangle(cornerRadius: DomChatTokens.bubbleRadius),
                kind: .chatBubble,
                display: display
            )
        } else {
            content
        }
    }
}

// MARK: - Context Circle Popover Details Sheet

private struct ContextDetailsSheet: View {
    let breakdown: ContextUsageBreakdown
    let modelName: String
    let display: DisplaySetting
    let palette: DomChatThemePalette

    var body: some View {
        NavigationStack {
            List {
                Section("Current Chat Window") {
                    LabeledContent("Active Model", value: modelName)
                    LabeledContent(
                        "Total Context Used",
                        value: "\(breakdown.usedInputTokens.formatted()) / \(breakdown.totalCapacityTokens.formatted()) tok"
                    )
                    LabeledContent("Reserved Output", value: "\(breakdown.reservedResponseTokens.formatted()) tok")
                    LabeledContent("Visible Messages", value: "\(breakdown.visibleMessageCount) / \(breakdown.totalMessageCount)")
                }

                Section("Category Breakdown") {
                    LabeledContent("System & Character", value: "\(breakdown.systemAndCharacterTokens.formatted()) tok")
                    LabeledContent("Presets & Lorebooks", value: "\(breakdown.lorebookAndPresetTokens.formatted()) tok")
                    LabeledContent("Chat History", value: "\(breakdown.historyTokens.formatted()) tok")
                    LabeledContent("Attachments", value: "\(breakdown.attachmentTokens.formatted()) tok")
                }

                if let prompt = breakdown.lastObservedPromptTokens {
                    Section("Last API Response Usage") {
                        LabeledContent("Prompt Tokens", value: prompt.formatted())
                        if let comp = breakdown.lastObservedCompletionTokens {
                            LabeledContent("Completion Tokens", value: comp.formatted())
                        }
                        if let cached = breakdown.lastObservedCachedTokens {
                            LabeledContent("Cached Prompt Tokens", value: cached.formatted())
                        }
                    }
                }
            }
            .navigationTitle("Context Breakdown")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
