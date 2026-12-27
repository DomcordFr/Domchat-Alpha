import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import DomChatContracts
import DomChatDesignSystem

public struct ChatScreen: View {
    private let settingsStore: any SettingsStoring
    private let chatService: any ChatServiceProtocol
    private let speechSynthesizer: (any SpeechSynthesizing)?
    private let keychain: (any KeychainStoring)?
    private let haptics: any HapticPerforming
    private let palette: DomChatThemePalette
    private let onOpenDrawer: () -> Void
    private let onOpenPresets: () -> Void
    private let onOpenAssistantPicker: () -> Void
    private let onOpenPersonas: (() -> Void)?
    private let onOpenLorebook: ((UUID) -> Void)?
    private let onOpenMemory: ((UUID) -> Void)?
    private let onEditAssistant: ((UUID) -> Void)?
    private let onOpenContextBudget: (() -> Void)?

    @State private var inputText: String = ""
    @State private var pendingAttachments: [ChatMessagePart] = []
    @FocusState private var composerFocused: Bool

    @State private var showPlusMenu = false
    @State private var showPhotoPicker = false
    @State private var showCameraPicker = false
    @State private var showDocPicker = false
    @State private var selectedPhotoItems: [PhotosPickerItem] = []

    @State private var showInspectorSheet = false
    @State private var showContextSheet = false
    @State private var showModelPicker = false
    @State private var showPersonaPicker = false
    @State private var showPresetsSheet = false
    @State private var showAuthorsNote = false
    @State private var showLorebooksSheet = false
    @State private var showWallpaperSheet = false
    @State private var showTextStylingSheet = false
    @State private var showReasoningSheet = false
    @State private var showSamplersSheet = false
    @State private var showStreamingAnimSheet = false
    @State private var showCreatorNotesSheet = false
    @State private var showContextBudgetSheet = false
    @State private var showExportSheet = false
    @State private var showExpandedComposer = false

    @State private var editingNode: MessageNode? = nil
    @State private var editDraftText = ""
    @State private var jumperVisible = false
    @State private var jumperHideTask: Task<Void, Never>? = nil
    @State private var moreActionsMessage: ChatMessage? = nil
    @State private var moreActionsNodeId: UUID? = nil
    @State private var selectiveCopyText: String? = nil
    @State private var webViewPreviewText: String? = nil
    @State private var zoomImagePath: String? = nil
    @State private var contextSourcesMessage: ChatMessage? = nil
    @State private var nodePendingDelete: UUID? = nil
    @State private var expandedCompaction = false
    @State private var isTemporaryChat = false
    @State private var speakingMessageId: UUID? = nil
    @State private var dismissedError: String? = nil

    public init(
        settingsStore: any SettingsStoring,
        chatService: any ChatServiceProtocol,
        speechSynthesizer: (any SpeechSynthesizing)? = nil,
        keychain: (any KeychainStoring)? = nil,
        haptics: any HapticPerforming,
        palette: DomChatThemePalette,
        onOpenDrawer: @escaping () -> Void,
        onOpenPresets: @escaping () -> Void,
        onOpenAssistantPicker: @escaping () -> Void,
        onOpenPersonas: (() -> Void)? = nil,
        onOpenLorebook: ((UUID) -> Void)? = nil,
        onOpenMemory: ((UUID) -> Void)? = nil,
        onEditAssistant: ((UUID) -> Void)? = nil,
        onOpenContextBudget: (() -> Void)? = nil
    ) {
        self.settingsStore = settingsStore
        self.chatService = chatService
        self.speechSynthesizer = speechSynthesizer
        self.keychain = keychain
        self.haptics = haptics
        self.palette = palette
        self.onOpenDrawer = onOpenDrawer
        self.onOpenPresets = onOpenPresets
        self.onOpenAssistantPicker = onOpenAssistantPicker
        self.onOpenPersonas = onOpenPersonas
        self.onOpenLorebook = onOpenLorebook
        self.onOpenMemory = onOpenMemory
        self.onEditAssistant = onEditAssistant
        self.onOpenContextBudget = onOpenContextBudget
    }

    private var display: DisplaySetting { settingsStore.displaySetting }
    private var activeAssistant: AssistantProfile {
        settingsStore.activeAssistant(for: chatService.activeConversation)
    }
    private var activePersona: UserPersona {
        settingsStore.personas.first(where: { $0.id == display.activePersonaId })
            ?? settingsStore.personas.first
            ?? UserPersona()
    }
    private var effectivePalette: DomChatThemePalette {
        if let overrideTheme = activeAssistant.overrideThemeId {
            return DomChatThemePalette.resolve(
                id: overrideTheme,
                dark: display.colorScheme != .light,
                isOled: display.uiSurfaceTier == .oled
            )
        }
        return palette
    }
    private var contextBreakdown: ContextUsageBreakdown {
        chatService.currentContextBreakdown
    }
    private var hasConversationContent: Bool {
        !chatService.activeConversation.messageNodes.isEmpty
    }

    public var body: some View {
        ZStack {
            // 1. Background Wallpaper + Fade / Blur Overlays
            chatBackdrop

            // 2. Main Chat Feed + Docked Chrome
            VStack(spacing: 0) {
                if !display.chatToolbarAtBottom {
                    Color.clear.frame(height: 62)
                }

                if !hasConversationContent && !composerFocused {
                    emptyChatStage
                } else {
                    messageScrollList
                }

                if let err = chatService.lastError, err != dismissedError {
                    errorBanner(err)
                }

                composerBar

                if display.chatToolbarAtBottom {
                    chatToolbar
                        .padding(.bottom, 8)
                }
            }

            // 3. Top Fade Overlay + Floating Top Toolbar
            if !display.chatToolbarAtBottom {
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [Color.black.opacity(0.95 * display.barGradientDensity), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 92)
                    .allowsHitTesting(false)
                    Spacer()
                }
                .ignoresSafeArea(edges: .top)

                VStack {
                    chatToolbar
                    Spacer()
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        // Keyboard Contract: Resign keyboard before every modal/sheet presentation
        .sheet(isPresented: $showInspectorSheet) {
            CharacterInspectorSheet(
                assistant: activeAssistant,
                settingsStore: settingsStore,
                haptics: haptics,
                onStartChat: { chosen in
                    Task { _ = await chatService.createNewConversation(assistantId: chosen.id) }
                },
                onEdit: { chosen in onEditAssistant?(chosen.id) },
                onExport: { chosen in
                    if let json = try? DomChatEncoderHelper.exportJSON(chosen) {
                        UIPasteboard.general.string = json
                        DomChatToastCenter.shared.show("Copied character V2 JSON", style: .success)
                    }
                },
                onClone: { chosen in
                    var copy = chosen
                    copy.id = UUID()
                    copy.name = "\(chosen.name) Copy"
                    copy.isDefault = false
                    settingsStore.assistants.append(copy)
                    DomChatToastCenter.shared.show("Cloned \(chosen.effectiveDisplayName)", style: .success)
                },
                onDelete: { chosen in
                    if !chosen.isDefault {
                        settingsStore.assistants.removeAll { $0.id == chosen.id }
                    }
                },
                onClose: { showInspectorSheet = false }
            )
            .presentationDetents([.fraction(0.92), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showContextSheet) {
            ContextUsagePopupSheet(
                breakdown: contextBreakdown,
                modelName: settingsStore.activeModel()?.model.displayName ?? "No Model Selected",
                settingsStore: settingsStore,
                haptics: haptics,
                onExportChat: {
                    showContextSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        showExportSheet = true
                    }
                },
                onClose: { showContextSheet = false }
            )
            .presentationDetents([.fraction(0.62), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showPlusMenu) {
            AddToChatSheet(
                assistant: activeAssistant,
                hasLorebooks: !settingsStore.lorebooks.isEmpty,
                supportsReasoning: settingsStore.activeModel()?.model.supportsReasoning ?? false,
                activeModelName: settingsStore.activeModel()?.model.displayName ?? "Select AI Model",
                activeLorebookCount: (chatService.activeConversation.enabledLorebookIds ?? activeAssistant.enabledLorebookIds).count,
                activeAuthorNoteDepth: chatService.activeConversation.authorNote.isEmpty ? nil : chatService.activeConversation.authorNoteDepth,
                activeTemperature: chatService.activeConversation.overrideTemperature ?? activeAssistant.temperature,
                onAction: handleAddToChatAction,
                onClose: { showPlusMenu = false }
            )
            .presentationDetents([.fraction(0.64), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showModelPicker) {
            ChatModelPickerSheet(
                settingsStore: settingsStore,
                selectedModelId: settingsStore.selectedChatModelId,
                onSelect: { _, model in
                    settingsStore.selectedChatModelId = model.id
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    showModelPicker = false
                },
                onClose: { showModelPicker = false }
            )
            .presentationDetents([.fraction(0.85), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showPersonaPicker) {
            PersonaPickerBottomSheet(
                settingsStore: settingsStore,
                onOpenPersonas: { onOpenPersonas?() },
                onClose: { showPersonaPicker = false }
            )
            .presentationDetents([.fraction(0.60), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showPresetsSheet) {
            PromptPresetsBottomSheet(
                settingsStore: settingsStore,
                onManagePresets: onOpenPresets,
                onClose: { showPresetsSheet = false }
            )
            .presentationDetents([.fraction(0.62), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showAuthorsNote) {
            AuthorsNoteSheet(
                initialNote: chatService.activeConversation.authorNote,
                initialDepth: chatService.activeConversation.authorNoteDepth,
                onSave: { note, depth in
                    chatService.updateActiveConversation { conv in
                        conv.authorNote = note
                        conv.authorNoteDepth = depth
                    }
                    haptics.perform(.success, enabled: display.enableUIHaptics)
                    DomChatToastCenter.shared.show("Updated Author's Note (depth \(depth))", style: .success)
                },
                onClose: { showAuthorsNote = false }
            )
            .presentationDetents([.fraction(0.62), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showLorebooksSheet) {
            LorebooksPickerSheet(
                settingsStore: settingsStore,
                assistant: activeAssistant,
                onOpenLorebook: onOpenLorebook,
                onClose: { showLorebooksSheet = false }
            )
            .presentationDetents([.fraction(0.60), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showWallpaperSheet) {
            PerChatWallpaperSheet(
                conversation: chatService.activeConversation,
                display: display,
                settingsStore: settingsStore,
                onApply: { path, blurStyle, blurRadius, heightFrac, dim in
                    chatService.updateActiveConversation { conv in
                        if let path {
                            conv.overrideWallpaperPath = path
                            conv.overrideWallpaperBlurStyle = blurStyle
                            conv.overrideWallpaperBlur = blurRadius
                            conv.overrideWallpaperBlurHeightFraction = heightFrac
                            conv.overrideWallpaperDim = dim
                        } else {
                            conv.overrideWallpaperPath = nil
                            conv.overrideWallpaperBlurStyle = nil
                            conv.overrideWallpaperBlur = nil
                            conv.overrideWallpaperBlurHeightFraction = nil
                            conv.overrideWallpaperDim = nil
                        }
                    }
                    haptics.perform(.success, enabled: display.enableUIHaptics)
                    DomChatToastCenter.shared.show(path == nil ? "Reset chat wallpaper to default" : "Chat wallpaper updated", style: .success)
                },
                onClose: { showWallpaperSheet = false }
            )
            .presentationDetents([.fraction(0.84), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showReasoningSheet) {
            ReasoningPickerSheet(
                settingsStore: settingsStore,
                assistant: activeAssistant,
                onClose: { showReasoningSheet = false }
            )
            .presentationDetents([.fraction(0.88), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showSamplersSheet) {
            ChatSamplersSheet(
                conversation: chatService.activeConversation,
                assistant: activeAssistant,
                onApply: { temp, topK, minP, topP, freq, pres, rep in
                    chatService.updateActiveConversation { conv in
                        conv.overrideTemperature = temp
                        conv.overrideTopK = topK
                        conv.overrideMinP = minP
                        conv.overrideTopP = topP
                        conv.overrideFrequencyPenalty = freq
                        conv.overridePresencePenalty = pres
                        conv.overrideRepetitionPenalty = rep
                    }
                    haptics.perform(.success, enabled: display.enableUIHaptics)
                    DomChatToastCenter.shared.show("Applied per-chat sampler overrides", style: .success)
                },
                onClose: { showSamplersSheet = false }
            )
            .presentationDetents([.fraction(0.82), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showStreamingAnimSheet) {
            StreamingAnimationSheet(settingsStore: settingsStore, onClose: { showStreamingAnimSheet = false })
                .presentationDetents([.fraction(0.55), .large])
                .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showCreatorNotesSheet) {
            CharacterNotesBottomSheet(assistant: activeAssistant, onClose: { showCreatorNotesSheet = false })
                .presentationDetents([.fraction(0.65), .large])
                .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showTextStylingSheet) {
            RpOptimizationsSettingsView(settingsStore: settingsStore)
                .presentationDetents([.fraction(0.82), .large])
        }
        .sheet(isPresented: $showContextBudgetSheet) {
            ContextBudgetSettingsView(settingsStore: settingsStore)
                .presentationDetents([.fraction(0.85), .large])
        }
        .sheet(isPresented: $showExpandedComposer) {
            VStack(spacing: 0) {
                DomChatSheetHeader(title: "Expand Composer", subtitle: "Write long roleplay turns comfortably", onClose: { showExpandedComposer = false })
                TextEditor(text: $inputText)
                    .scrollContentBackground(.hidden)
                    .font(.body)
                    .foregroundStyle(.white)
                    .padding(14)
                    .background(Color.black)
                HStack {
                    Text("\(inputText.split(whereSeparator: \.isWhitespace).count) words · \(inputText.count) chars")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.55))
                    Spacer()
                    Button("Done") { showExpandedComposer = false }
                        .domChatOledButtonStyle(emphasized: true)
                }
                .padding(16)
            }
            .background(Color.black.ignoresSafeArea())
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: Binding(
            get: { moreActionsMessage != nil },
            set: { if !$0 { moreActionsMessage = nil; moreActionsNodeId = nil } }
        )) {
            if let msg = moreActionsMessage, let nid = moreActionsNodeId {
                ChatMessageActionsSheet(
                    message: msg,
                    isSpeaking: (speechSynthesizer?.isSpeaking == true) && speakingMessageId == msg.id,
                    onSelectiveCopy: { selectiveCopyText = msg.plainText },
                    onWebViewPreview: msg.plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : { webViewPreviewText = msg.plainText },
                    onToggleTTS: { toggleTTS(for: msg) },
                    onFork: { Task { _ = await chatService.forkConversation(upToMessageId: msg.id) } },
                    onRequestDelete: { nodePendingDelete = nid },
                    onClose: { moreActionsMessage = nil; moreActionsNodeId = nil }
                )
                .presentationDetents([.fraction(0.60)])
                .presentationDragIndicator(.hidden)
            }
        }
        .sheet(isPresented: Binding(
            get: { webViewPreviewText != nil },
            set: { if !$0 { webViewPreviewText = nil } }
        )) {
            if let html = webViewPreviewText {
                WebViewMessagePreviewSheet(html: html, isDark: effectivePalette.isDark, onClose: { webViewPreviewText = nil })
                    .presentationDetents([.large])
                    .presentationDragIndicator(.hidden)
            }
        }
        .sheet(isPresented: Binding(
            get: { selectiveCopyText != nil },
            set: { if !$0 { selectiveCopyText = nil } }
        )) {
            if let text = selectiveCopyText {
                ChatMessageCopySheet(text: text, onClose: { selectiveCopyText = nil })
                    .presentationDetents([.fraction(0.85), .large])
                    .presentationDragIndicator(.hidden)
            }
        }
        .sheet(isPresented: Binding(
            get: { zoomImagePath != nil },
            set: { if !$0 { zoomImagePath = nil } }
        )) {
            if let path = zoomImagePath {
                ZoomableImageSheet(path: path)
            }
        }
        .sheet(isPresented: Binding(
            get: { contextSourcesMessage != nil },
            set: { if !$0 { contextSourcesMessage = nil } }
        )) {
            if let msg = contextSourcesMessage {
                ContextSourcesSheet(
                    message: msg,
                    assistant: activeAssistant,
                    settingsStore: settingsStore,
                    onOpenLorebook: onOpenLorebook,
                    onOpenMemory: { onOpenMemory?(activeAssistant.id) },
                    onClose: { contextSourcesMessage = nil }
                )
                .presentationDetents([.fraction(0.75), .large])
                .presentationDragIndicator(.hidden)
            }
        }
        .sheet(isPresented: $showExportSheet) {
            ChatExportSheet(conversation: chatService.activeConversation, chatService: chatService)
                .presentationDetents([.medium])
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhotoItems, matching: .images)
        .sheet(isPresented: $showCameraPicker) {
            CameraCapturePicker { data in
                if let data, let path = saveAttachmentTempFile(data: data, ext: "jpg") {
                    pendingAttachments.append(.image(id: UUID(), localPathOrURL: path, mimeType: "image/jpeg"))
                }
            }
            .ignoresSafeArea()
        }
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
        .domChatDestructiveConfirm(
            isPresented: Binding(
                get: { nodePendingDelete != nil },
                set: { if !$0 { nodePendingDelete = nil } }
            ),
            title: "Delete Message?",
            message: "Remove this message (or active swipe version) from the conversation?",
            confirmLabel: "Delete"
        ) {
            if let nid = nodePendingDelete {
                if editingNode?.id == nid {
                    editingNode = nil
                    inputText = ""
                }
                haptics.perform(.thud, enabled: display.enableUIHaptics)
                Task { await chatService.deleteMessageVersion(nodeId: nid) }
            }
            nodePendingDelete = nil
        }
        .onChange(of: chatService.activeConversation.id) { _, _ in
            editingNode = nil
            editDraftText = ""
            dismissedError = nil
            speakingMessageId = nil
        }
    }

    // MARK: - Backdrop Wallpaper (120fps Async Decoding)

    @ViewBuilder
    private var chatBackdrop: some View {
        let conv = chatService.activeConversation
        let wpPath = conv.overrideWallpaperPath ?? activeAssistant.overrideWallpaperPath ?? display.globalBackgroundPath
        let wpBlur = conv.overrideWallpaperBlur ?? display.globalBackgroundBlur
        let wpDim = conv.overrideWallpaperDim ?? display.globalBackgroundDim
        ZStack(alignment: .bottom) {
            effectivePalette.background.ignoresSafeArea()
            if let wpPath {
                DomChatLocalImageView(pathOrURL: wpPath, maxPixelDimension: 1400, contentMode: .fill)
                    .ignoresSafeArea()
                    .blur(radius: wpBlur * 0.45)
                    .overlay(effectivePalette.background.opacity(wpDim).ignoresSafeArea())
            }
            // Bottom 200pt fade behind composer when not transparent-bottom-blur
            if display.chatMessageStyle != .transparentBottomBlur {
                LinearGradient(
                    colors: [.clear, effectivePalette.background.opacity(0.92 * display.barGradientDensity)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 200)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
            }
        }
    }

    // MARK: - ChatToolbar (48pt Hamburger, Center Title -> CharacterInspector, ContextMeter 27pt Ring, Morphing 48<->96pt Right Pill)

    private var chatToolbar: some View {
        let dark = effectivePalette.isDark
        return AdaptiveGlassContainer(spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    DomChatKeyboard.dismiss()
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    onOpenDrawer()
                } label: {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(effectivePalette.onSurface)
                        .frame(width: 48, height: 48)
                        .adaptiveGlassSurface(in: Circle(), kind: .uiChrome, display: display, interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("domchat_drawer_button")

                // Center Title -> Opens CharacterInspectorSheet (transparent pill matching Android)
                Button {
                    DomChatKeyboard.dismiss()
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    showInspectorSheet = true
                } label: {
                    Text(chatService.activeConversation.title.isEmpty ? activeAssistant.effectiveChatName : chatService.activeConversation.title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(effectivePalette.onSurface)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)

                // Android ChatToolbar has NO context circle in the top bar (left menu, centered title, right morphing pill)
                // Morphing Right Action Pill (96pt in NewChat vs 48pt in active chat)
                HStack(spacing: 0) {
                    if !hasConversationContent {
                        Button {
                            DomChatKeyboard.dismiss()
                            haptics.perform(.tick, enabled: display.enableUIHaptics)
                            isTemporaryChat.toggle()
                        } label: {
                            Image(systemName: isTemporaryChat ? "eye.slash.fill" : "clock.arrow.circlepath")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(isTemporaryChat ? Color(rgbHex: 0x34D399) : effectivePalette.onSurface)
                                .frame(width: 48, height: 48)
                        }
                        .buttonStyle(.plain)

                        Button {
                            DomChatKeyboard.dismiss()
                            haptics.perform(.pop, enabled: display.enableUIHaptics)
                            onOpenAssistantPicker()
                        } label: {
                            DomChatAvatarView(
                                source: activeAssistant.avatar,
                                fallbackName: activeAssistant.effectiveChatName,
                                size: 30,
                                tint: effectivePalette.primary
                            )
                            .frame(width: 48, height: 48)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            DomChatKeyboard.dismiss()
                            haptics.perform(.pop, enabled: display.enableUIHaptics)
                            isTemporaryChat = false
                            editingNode = nil
                            inputText = ""
                            Task {
                                _ = await chatService.createNewConversation(assistantId: activeAssistant.id)
                            }
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(effectivePalette.onSurface)
                                .frame(width: 48, height: 48)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(width: hasConversationContent ? 48 : 96, height: 48)
                .adaptiveGlassSurface(in: Capsule(), kind: .uiChrome, display: display, interactive: true)
                .animation(.spring(response: 0.34, dampingFraction: 0.72), value: hasConversationContent)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    // MARK: - Empty / New Chat Stage

    private var emptyChatStage: some View {
        ScrollView {
            VStack(spacing: 18) {
                Spacer(minLength: 48)

                if isTemporaryChat {
                    VStack(spacing: 8) {
                        Image(systemName: "eye.slash.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(.white.opacity(0.8))
                        Text("Temporary Chat")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.white)
                        Text("Messages won't be saved to permanent history.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.60))
                    }
                    .padding(.vertical, 20)
                } else {
                    switch display.newChatHeaderStyle {
                    case .bigIcon:
                        VStack(spacing: 12) {
                            if display.showNewChatAvatar {
                                Button(action: onOpenAssistantPicker) {
                                    DomChatAvatarView(
                                        source: activeAssistant.avatar,
                                        fallbackName: activeAssistant.effectiveChatName,
                                        size: 80,
                                        tint: effectivePalette.primary
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                            Text(activeAssistant.effectiveChatName)
                                .font(.system(size: 24, weight: .medium))
                                .foregroundStyle(effectivePalette.onSurface)
                        }
                    case .greeting:
                        HStack(spacing: 12) {
                            if display.showNewChatAvatar {
                                Button(action: onOpenAssistantPicker) {
                                    DomChatAvatarView(
                                        source: activeAssistant.avatar,
                                        fallbackName: activeAssistant.effectiveChatName,
                                        size: 44,
                                        tint: effectivePalette.primary
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                            Text("Ready to chat with \(activeAssistant.effectiveChatName)")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(effectivePalette.onSurface)
                        }
                    case .none:
                        EmptyView()
                    }
                }

                // 2x2 Action Pills (`Continue Story`, `Describe Scene`, `Take Action`, `Inner Thoughts`)
                // Match Android NewChatContent.kt: populate composer & focus keyboard instead of auto-sending
                if display.newChatContentStyle == .actions || display.newChatContentStyle == .templates {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        starterActionButton("Continue Story", icon: "book.fill") {
                            inputText = "*takes a breath and continues from the moment we paused...* "
                            composerFocused = true
                        }
                        starterActionButton("Describe Scene", icon: "sparkles") {
                            inputText = "*looks around and describes the surrounding atmosphere and sensory details...* "
                            composerFocused = true
                        }
                        starterActionButton("Take Action", icon: "play.fill") {
                            inputText = "*steps forward with resolve and takes a decisive action...* "
                            composerFocused = true
                        }
                        starterActionButton("Inner Thoughts", icon: "lightbulb.fill") {
                            inputText = "*reflects quietly on what just unfolded, weighing inner feelings...* "
                            composerFocused = true
                        }
                    }
                    .padding(.top, 8)
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        .onTapGesture { DomChatKeyboard.dismiss() }
    }

    private func starterActionButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            DomChatKeyboard.dismiss()
            haptics.perform(.pop, enabled: display.enableUIHaptics)
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.caption)
                Text(title).font(.caption.weight(.semibold)).lineLimit(1)
            }
            .foregroundStyle(effectivePalette.onSurface)
            .frame(maxWidth: .infinity).frame(height: 42)
            .adaptiveGlassSurface(in: Capsule(), kind: .uiChrome, display: display, interactive: true)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 120fps Message Feed (`Equatable` History + Isolated Streaming Turn + CompactionBadge + 4-Button MessageJumper)

    private var messageScrollList: some View {
        ScrollViewReader { proxy in
            let nodes = chatService.activeConversation.messageNodes
            ZStack(alignment: display.messageJumperOnLeft ? .leading : .trailing) {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        if let summary = chatService.activeConversation.compactedSummary, !summary.isEmpty {
                            compactionBadgeCard(summary: summary)
                        }

                        ForEach(Array(nodes.enumerated()), id: \.element.id) { idx, node in
                            let depthFromEnd = max(0, nodes.count - 1 - idx)
                            let renderedText = chatService.displayText(for: node.currentMessage, messageIndexFromEnd: depthFromEnd)
                            let isLastStreaming = (idx == nodes.count - 1) && chatService.isGenerating
                            let lastAssistantIndex = nodes.lastIndex(where: { $0.role == .assistant })

                            MessageNodeBubbleView(
                                node: node,
                                renderedText: renderedText,
                                assistantAvatar: activeAssistant.avatar,
                                assistantName: activeAssistant.effectiveChatName,
                                personaAvatar: activePersona.avatar,
                                personaName: activePersona.name,
                                display: display,
                                palette: effectivePalette,
                                isStreamingLast: isLastStreaming,
                                isFirstMessage: idx == 0,
                                isLastAssistantMessage: (idx == lastAssistantIndex),
                                onRegenerate: { Task { await chatService.regenerateLastResponse() } },
                                onSwitchBranch: { delta in Task { await chatService.switchVersion(nodeId: node.id, delta: delta) } },
                                onFork: { Task { _ = await chatService.forkConversation(upToMessageId: node.currentMessage.id) } },
                                onEdit: {
                                    editingNode = node
                                    editDraftText = node.currentMessage.plainText
                                    inputText = node.currentMessage.plainText
                                    composerFocused = true
                                },
                                onMore: {
                                    DomChatKeyboard.dismiss()
                                    moreActionsMessage = node.currentMessage
                                    moreActionsNodeId = node.id
                                },
                                onDelete: {
                                    DomChatKeyboard.dismiss()
                                    nodePendingDelete = node.id
                                },
                                onCopy: {
                                    UIPasteboard.general.string = node.currentMessage.plainText
                                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                                    DomChatToastCenter.shared.show("Copied message", style: .success)
                                },
                                onTapAvatar: { av in
                                    if case .file(let path) = av {
                                        DomChatKeyboard.dismiss()
                                        zoomImagePath = path
                                    }
                                },
                                onTapImage: { path in
                                    DomChatKeyboard.dismiss()
                                    zoomImagePath = path
                                },
                                onInspectSources: {
                                    DomChatKeyboard.dismiss()
                                    contextSourcesMessage = node.currentMessage
                                }
                            )
                            .id(node.id)
                        }
                        Color.clear.frame(height: 8).id("bottom_anchor")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
                .scrollDismissesKeyboard(.interactively)
                .domChatFadeEdges(topHeight: 16, bottomHeight: 20)
                .onTapGesture { DomChatKeyboard.dismiss() }
                .onChange(of: nodes.count) { _, _ in
                    withAnimation(.easeOut(duration: 0.25)) {
                        proxy.scrollTo("bottom_anchor", anchor: .bottom)
                    }
                }
                .onChange(of: nodes.last?.currentMessage.plainText.count ?? 0) { _, _ in
                    if chatService.isGenerating {
                        proxy.scrollTo("bottom_anchor", anchor: .bottom)
                    }
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 6).onChanged { _ in
                        revealJumperTemporarily()
                    }
                )

                // 4-Button Floating MessageJumper (auto-hides 1.5s after scroll stops matching Android)
                if display.showMessageJumper && nodes.count > 2 && jumperVisible {
                    VStack(spacing: 8) {
                        jumperBtn("chevron.up.2") {
                            revealJumperTemporarily()
                            if let first = nodes.first {
                                withAnimation { proxy.scrollTo(first.id, anchor: .top) }
                            }
                        }
                        jumperBtn("chevron.up") {
                            revealJumperTemporarily()
                            let target = nodes[max(0, nodes.count - 3)].id
                            withAnimation { proxy.scrollTo(target, anchor: .top) }
                        }
                        jumperBtn("chevron.down") {
                            revealJumperTemporarily()
                            let target = nodes[max(0, nodes.count - 2)].id
                            withAnimation { proxy.scrollTo(target, anchor: .center) }
                        }
                        jumperBtn("chevron.down.2") {
                            revealJumperTemporarily()
                            withAnimation { proxy.scrollTo("bottom_anchor", anchor: .bottom) }
                        }
                    }
                    .padding(.horizontal, 8)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
        }
    }

    private func revealJumperTemporarily() {
        jumperHideTask?.cancel()
        if !jumperVisible {
            withAnimation(.easeOut(duration: 0.16)) { jumperVisible = true }
        }
        jumperHideTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.24)) { jumperVisible = false }
        }
    }

    private func jumperBtn(_ icon: String, action: @escaping () -> Void) -> some View {
        Button {
            haptics.perform(.tick, enabled: display.enableUIHaptics)
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(effectivePalette.onSurface.opacity(0.88))
                .frame(width: 34, height: 34)
                .adaptiveGlassSurface(in: Circle(), kind: .uiChrome, display: display, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private func compactionBadgeCard(summary: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                haptics.perform(.pop, enabled: display.enableUIHaptics)
                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                    expandedCompaction.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Circle().fill(Color(rgbHex: 0x10B981)).frame(width: 8, height: 8)
                    Text("Compacted — turn \(chatService.activeConversation.compactedUpToIndex) summarized")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    Image(systemName: expandedCompaction ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.60))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.black, in: Capsule())
                .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
            }
            .buttonStyle(.plain)

            if expandedCompaction {
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.82))
                    .lineSpacing(4)
                    .padding(10)
                    .background(Color.black, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
            }
        }
        .padding(.horizontal, 6)
    }

    // MARK: - Composer Bar (`48pt +` Button, `min 48pt` Capsule, `36pt` Embedded Persona/Send/Stop Circle)

    private var composerBar: some View {
        VStack(spacing: 8) {
            if !pendingAttachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(pendingAttachments) { part in
                            ZStack(alignment: .topTrailing) {
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color.black)
                                    .frame(width: 58, height: 58)
                                    .overlay {
                                        switch part {
                                        case .image(_, let path, _):
                                            DomChatLocalImageView(pathOrURL: path, maxPixelDimension: 180, contentMode: .fill)
                                                .frame(width: 58, height: 58)
                                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                        case .document(_, _, let name, _):
                                            Text(name)
                                                .font(.system(size: 9))
                                                .lineLimit(2)
                                                .padding(4)
                                                .foregroundStyle(.white)
                                        default:
                                            Image(systemName: "paperclip").foregroundStyle(.white)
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
                    .padding(.horizontal, 16)
                }
            }

            if editingNode != nil {
                HStack(spacing: 8) {
                    Image(systemName: "pencil")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(effectivePalette.primary)
                    Text("Editing message")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(effectivePalette.onSurface)
                    Spacer()
                    Button("Cancel") {
                        editingNode = nil
                        inputText = ""
                        DomChatKeyboard.dismiss()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(effectivePalette.onSurfaceVariant)
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(effectivePalette.surfaceContainer, in: Capsule())
                .overlay(Capsule().strokeBorder(effectivePalette.outlineVariant, lineWidth: 0.5))
                .padding(.horizontal, 16)
            }

            HStack(alignment: .bottom, spacing: 8) {
                Button {
                    DomChatKeyboard.dismiss()
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    showPlusMenu = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(effectivePalette.onSurface)
                        .frame(width: 48, height: 48)
                        .adaptiveGlassSurface(in: Circle(), kind: .uiChrome, display: display, interactive: true)
                }
                .buttonStyle(.plain)

                HStack(alignment: .bottom, spacing: 8) {
                    TextField(
                        "",
                        text: $inputText,
                        prompt: Text("Message \(activeAssistant.effectiveChatName)").foregroundStyle(effectivePalette.onSurfaceVariant.opacity(0.7)),
                        axis: .vertical
                    )
                    .focused($composerFocused)
                    .font(.body)
                    .foregroundStyle(effectivePalette.onSurface)
                    .tint(effectivePalette.primary)
                    .lineLimit(1...5)
                    .padding(.leading, 14)
                    .padding(.vertical, 12)

                    let hasContent = !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !pendingAttachments.isEmpty

                    // Fullscreen expand button when message grows multiline (matches MinimalChatInput.kt:1149-1158)
                    if inputText.count > 70 || inputText.contains("\n") {
                        Button {
                            DomChatKeyboard.dismiss()
                            haptics.perform(.pop, enabled: display.enableUIHaptics)
                            showExpandedComposer = true
                        } label: {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(effectivePalette.onSurfaceVariant)
                                .frame(width: 26, height: 26)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Expand Composer")
                    }

                    // Compact 16pt liquid-glass context circle inside composer bar (matches MinimalChatInput.kt:1167-1190)
                    Button {
                        DomChatKeyboard.dismiss()
                        haptics.perform(.pop, enabled: display.enableUIHaptics)
                        showContextSheet = true
                    } label: {
                        let frac = max(0.0, min(1.0, contextBreakdown.utilizationFraction))
                        let ringTint: Color = frac >= 0.95
                            ? Color(rgbHex: 0xE53935)
                            : (frac >= 0.82 ? Color(rgbHex: 0xFFC857) : effectivePalette.primary)
                        ZStack {
                            Circle()
                                .strokeBorder(
                                    effectivePalette.isDark
                                        ? AnyShapeStyle(DomChatTokens.specularBorderSubtle)
                                        : AnyShapeStyle(DomChatTokens.lightSpecularBorder),
                                    lineWidth: effectivePalette.isDark ? 0.8 : 1.0
                                )
                                .frame(width: 16, height: 16)
                            if frac > 0.02 {
                                Circle()
                                    .trim(from: 0, to: CGFloat(frac))
                                    .stroke(ringTint, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                                    .frame(width: 16, height: 16)
                                    .animation(.spring(response: 0.34, dampingFraction: 0.78), value: frac)
                            }
                        }
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Context Usage")

                    if chatService.isGenerating {
                        OrbitalStopButton {
                            DomChatKeyboard.dismiss()
                            haptics.perform(.cancel, enabled: display.enableUIHaptics)
                            chatService.stopGeneration()
                        }
                        .padding(6)
                    } else if hasContent {
                        Button {
                            DomChatKeyboard.dismiss()
                            let textToSend = inputText
                            if let node = editingNode {
                                editingNode = nil
                                inputText = ""
                                haptics.perform(.success, enabled: display.enableUIHaptics)
                                Task { await chatService.editMessage(nodeId: node.id, newText: textToSend) }
                            } else {
                                let atts = pendingAttachments
                                let shouldPersist = !isTemporaryChat
                                inputText = ""
                                pendingAttachments = []
                                haptics.perform(.send, enabled: display.enableUIHaptics)
                                Task { await chatService.sendUserMessage(textToSend, attachments: atts, persist: shouldPersist) }
                            }
                        } label: {
                            Image(systemName: editingNode != nil ? "checkmark" : "arrow.up")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36)
                                .adaptiveGlassSurface(in: Circle(), kind: .uiChrome, display: display, interactive: true)
                                .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)
                        .padding(6)
                    } else {
                        Button {
                            DomChatKeyboard.dismiss()
                            haptics.perform(.pop, enabled: display.enableUIHaptics)
                            showPersonaPicker = true
                        } label: {
                            DomChatAvatarView(
                                source: activePersona.avatar,
                                fallbackName: activePersona.name,
                                size: 36,
                                tint: effectivePalette.primary
                            )
                        }
                        .padding(6)
                        .buttonStyle(.plain)
                    }
                }
                .frame(minHeight: 48)
                .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 24, style: .continuous), kind: .uiChrome, display: display)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
        }
        .domChatKeyboardDoneToolbar()
    }

    private func errorBanner(_ err: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
            Text(err).font(.caption).foregroundStyle(.white).lineLimit(2)
            Spacer()
            Button { dismissedError = err } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.60))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.88), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.red.opacity(0.45), lineWidth: 0.6))
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    // MARK: - Helpers

    private func handleAddToChatAction(_ action: AddToChatAction) {
        switch action {
        case .pickPhotos: showPhotoPicker = true
        case .pickFiles: showDocPicker = true
        case .pickCamera:
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                showCameraPicker = true
            } else {
                DomChatToastCenter.shared.show("Camera is not available on this device", style: .warning)
            }
        case .creatorNotes: showCreatorNotesSheet = true
        case .promptPresets: showPresetsSheet = true
        case .authorsNote: showAuthorsNote = true
        case .lorebooks: showLorebooksSheet = true
        case .wallpaperEffects: showWallpaperSheet = true
        case .textStyling: showTextStylingSheet = true
        case .selectModel: showModelPicker = true
        case .contextBudget: showContextBudgetSheet = true
        case .reasoning: showReasoningSheet = true
        case .samplers: showSamplersSheet = true
        case .streamingAnimation: showStreamingAnimSheet = true
        }
    }

    private func toggleTTS(for message: ChatMessage) {
        if speechSynthesizer?.isSpeaking == true && speakingMessageId == message.id {
            speechSynthesizer?.stop()
            speakingMessageId = nil
        } else {
            speakingMessageId = message.id
            let filtered = TtsFilterRule.apply(to: message.plainText, rules: settingsStore.ttsTextFilters)
            guard !filtered.isEmpty else {
                speakingMessageId = nil
                return
            }
            let ttsProv = settingsStore.activeTTSProvider()
            let ttsKey = ttsProv.flatMap { keychain?.loadSecret(forKey: "tts.\($0.id.uuidString)") }
            speechSynthesizer?.speak(
                filtered,
                provider: ttsProv,
                apiKey: ttsKey,
                rate: display.ttsSpeechRate,
                pitch: display.ttsPitch
            )
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(900))
                if let err = speechSynthesizer?.lastTTSError, !err.isEmpty {
                    DomChatToastCenter.shared.show("TTS error: \(err)", style: .warning)
                }
            }
        }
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

// MARK: - ContextMeterButton (Pure 27pt Circular Arc Gauge inside 48pt Circle)

private struct ContextMeterButton: View {
    let fraction: Double
    let primaryColor: Color
    let trackColor: Color
    let display: DisplaySetting
    let action: () -> Void

    private var ringColor: Color {
        if fraction >= 0.95 { return Color(rgbHex: 0xE53935) }
        if fraction >= 0.82 { return Color(rgbHex: 0xFFC857) }
        return primaryColor
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .stroke(trackColor, lineWidth: 3.5)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0.03, min(1.0, fraction))))
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(response: 0.34, dampingFraction: 0.78), value: fraction)
            }
            .frame(width: 27, height: 27)
            .frame(width: 48, height: 48)
            .adaptiveGlassSurface(in: Circle(), kind: .uiChrome, display: display, interactive: true)
        }
        .buttonStyle(.plain)
    }
}

private struct OrbitalStopButton: View {
    let action: () -> Void
    @State private var spinning = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Color(rgbHex: 0x5A0C0C).opacity(0.45))
                Circle()
                    .trim(from: 0.0, to: 0.30)
                    .stroke(Color(rgbHex: 0xFF5A5A), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .rotationEffect(.degrees(spinning ? 360 : 0))
                    .animation(.linear(duration: 1.0).repeatForever(autoreverses: false), value: spinning)
                    .padding(1.5)
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Color(rgbHex: 0xFF1E1E))
                    .frame(width: 11, height: 11)
            }
            .frame(width: 36, height: 36)
        }
        .buttonStyle(.plain)
        .onAppear { spinning = true }
    }
}

// MARK: - 120fps Equatable Message Bubble View (Collapsed Actions Default + Exact Toolbar Order)

private struct MessageNodeBubbleView: View {
    let node: MessageNode
    let renderedText: String
    let assistantAvatar: AvatarSource
    let assistantName: String
    let personaAvatar: AvatarSource
    let personaName: String
    let display: DisplaySetting
    let palette: DomChatThemePalette
    let isStreamingLast: Bool
    let isFirstMessage: Bool
    let isLastAssistantMessage: Bool
    let onRegenerate: () -> Void
    let onSwitchBranch: (Int) -> Void
    let onFork: () -> Void
    let onEdit: () -> Void
    let onMore: () -> Void
    let onDelete: () -> Void
    let onCopy: () -> Void
    let onTapAvatar: (AvatarSource) -> Void
    let onTapImage: (String) -> Void
    let onInspectSources: () -> Void

    @State private var showReasoning = false
    @State private var actionsExpanded = false
    @State private var webViewHeight: CGFloat = 120
    @State private var branchDirection: CGFloat = 1
    @State private var swipeDragX: CGFloat = 0
    @State private var swipeThresholdCrossed = false

    private var message: ChatMessage { node.currentMessage }
    private var isUser: Bool { message.role == .user }

    private var shouldShowActions: Bool {
        actionsExpanded || (!isUser && (renderedText.isEmpty || isFirstMessage))
    }

    private func truncatedSpeakerName(_ raw: String) -> String {
        let words = raw.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ")
        if words.count <= 3 { return raw }
        return words.prefix(3).joined(separator: " ")
    }

    private func formattedTimestamp(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private var hasReasoningPill: Bool {
        !isUser && message.reasoningText != nil && display.reasoningPreviewEnabled
    }

    private var thinkingDurationLabel: String? {
        if let ms = message.generationDurationMs, ms > 0 {
            let secs = Double(ms) / 1000.0
            return secs < 10 ? String(format: "for %.1fs", secs) : String(format: "for %.0fs", secs)
        }
        return nil
    }

    var body: some View {
        let dark = palette.isDark
        let subtleBorder = dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder
        let headerNameColor = dark ? Color.white : Color(rgbHex: 0x18181B)
        let headerTimeColor = dark ? Color.white.opacity(0.55) : Color(rgbHex: 0x52525B)

        VStack(alignment: isUser ? .trailing : .leading, spacing: 4) {
            // Header Row — Matches Android ChatMessageV2.kt:2480-2610
            if isUser {
                HStack(spacing: 8) {
                    Text(formattedTimestamp(message.createdAt))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(headerTimeColor)
                    Text(truncatedSpeakerName(personaName))
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(headerNameColor)
                    if display.showUserAvatarInHeader {
                        Button { onTapAvatar(personaAvatar) } label: {
                            DomChatAvatarView(source: personaAvatar, fallbackName: personaName, size: 36, tint: palette.primary)
                                .overlay(Circle().strokeBorder(subtleBorder, lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 1)
            } else if hasReasoningPill {
                // WITH ACTIVITIES: [Name Timestamp] above [36pt Avatar] [Compact ActivityPill]
                if display.showModelName {
                    HStack(spacing: 8) {
                        Text(truncatedSpeakerName(assistantName))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(headerNameColor)
                            .lineLimit(1)
                        Text(formattedTimestamp(message.createdAt))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(headerTimeColor)
                    }
                }

                if let reasoning = message.reasoningText {
                    HStack(alignment: .top, spacing: 6) {
                        Button { onTapAvatar(assistantAvatar) } label: {
                            DomChatAvatarView(source: assistantAvatar, fallbackName: assistantName, size: 36, tint: palette.primary)
                                .overlay(Circle().strokeBorder(subtleBorder, lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)

                        // Compact morphing ActivityPill matching Android ActivityPill.kt (36pt tall, 20pt radius, live elapsed timer + shimmer)
                        Button {
                            withAnimation(.spring(response: 0.36, dampingFraction: 0.74)) {
                                showReasoning.toggle()
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(spacing: 8) {
                                    Image(systemName: "lightbulb")
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundStyle(palette.onSurface.opacity(0.85))
                                    HStack(spacing: 3.5) {
                                        Text(isStreamingLast ? "Reasoning" : "Reasoned")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(palette.onSurface)
                                        if isStreamingLast {
                                            TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
                                                let elapsed = max(0.0, ctx.date.timeIntervalSince(message.createdAt))
                                                Text(elapsed < 10 ? String(format: "%.1fs", elapsed) : String(format: "%.0fs", elapsed))
                                                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                                                    .foregroundStyle(palette.onSurfaceVariant)
                                            }
                                        } else if !showReasoning, let dur = thinkingDurationLabel {
                                            Text(dur)
                                                .font(.system(size: 12, weight: .medium).monospacedDigit())
                                                .foregroundStyle(palette.onSurface.opacity(0.85))
                                        }
                                    }
                                    if showReasoning, let dur = thinkingDurationLabel, !isStreamingLast {
                                        Spacer(minLength: 12)
                                        Text(dur.replacingOccurrences(of: "for ", with: ""))
                                            .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                                            .foregroundStyle(palette.onSurfaceVariant)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .frame(height: 36)
                                .domChatShimmerSweep(active: isStreamingLast)

                                DomChatExpandableContent(visible: showReasoning) {
                                    ScrollView {
                                        RoleplayRichTextView(
                                            text: reasoning,
                                            display: display,
                                            palette: palette,
                                            isUser: false,
                                            isStreaming: isStreamingLast,
                                            messageId: "\(message.id.uuidString)-reason"
                                        )
                                        .font(.caption)
                                        .opacity(0.88)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 14)
                                        .padding(.bottom, isStreamingLast ? 18 : 14)
                                    }
                                    .frame(maxHeight: isStreamingLast ? 120 : 280)
                                    .domChatFadeEdges(topHeight: isStreamingLast ? 14 : 24, bottomHeight: isStreamingLast ? 18 : 28)
                                }
                            }
                            .frame(maxWidth: showReasoning ? .infinity : nil, alignment: .leading)
                            .adaptiveGlassSurface(
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous),
                                kind: .chatBubble,
                                display: display,
                                interactive: true
                            )
                        }
                        .buttonStyle(.plain)
                        .onChange(of: isStreamingLast) { _, streaming in
                            if !streaming && display.autoCloseThinking && showReasoning {
                                withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) { showReasoning = false }
                            }
                        }
                    }
                    .padding(.bottom, 2)
                }
            } else if display.showModelName {
                // WITHOUT ACTIVITIES: [36pt Avatar] [Name Timestamp] (no model badge chip)
                HStack(spacing: 8) {
                    Button { onTapAvatar(assistantAvatar) } label: {
                        DomChatAvatarView(source: assistantAvatar, fallbackName: assistantName, size: 36, tint: palette.primary)
                            .overlay(Circle().strokeBorder(subtleBorder, lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                    Text(truncatedSpeakerName(assistantName))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(headerNameColor)
                        .lineLimit(1)
                    Text(formattedTimestamp(message.createdAt))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(headerTimeColor)
                }
                .padding(.bottom, 2)
            }

            // Attachments
            let mediaParts = message.parts.filter {
                if case .image = $0 { return true }
                if case .document = $0 { return true }
                return false
            }
            if !mediaParts.isEmpty {
                HStack(spacing: 8) {
                    ForEach(mediaParts) { part in
                        switch part {
                        case .image(_, let pathOrURL, _):
                            Button { onTapImage(pathOrURL) } label: {
                                DomChatLocalImageView(pathOrURL: pathOrURL, maxPixelDimension: 420, contentMode: .fill)
                                    .frame(width: 120, height: 120)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        case .document(_, _, let name, _):
                            Label(name, systemImage: "doc.fill")
                                .font(.caption)
                                .foregroundStyle(palette.onSurface)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(palette.surfaceContainer, in: Capsule())
                                .overlay(Capsule().strokeBorder(subtleBorder, lineWidth: 0.5))
                        default:
                            EmptyView()
                        }
                    }
                }
            }

            // Message Body (85% width cap, Glass/Frosted/OLED tiers, Messenger blue option, Light Mode)
            if !renderedText.isEmpty {
                let useBubble = (isUser || display.showAssistantBubbles) && display.chatMessageStyle != .transparentBottomBlur
                let isMessengerUser = isUser && display.chatMessageStyle == .messenger
                let cornerR: CGFloat = display.chatMessageStyle == .messenger ? 14 : 20
                let bubbleShape = RoundedRectangle(cornerRadius: cornerR, style: .continuous)

                Group {
                    if !isUser && HtmlBlockDetector.containsRenderableHtml(renderedText) {
                        HtmlCardWebView(
                            htmlContent: renderedText,
                            isDark: dark,
                            fontScale: display.fontSizeRatio,
                            measuredHeight: $webViewHeight
                        )
                        .frame(height: webViewHeight)
                    } else {
                        RoleplayRichTextView(
                            text: renderedText,
                            display: display,
                            palette: isMessengerUser
                                ? DomChatThemePalette(id: palette.id, isDark: true, primary: .white, onPrimary: .black, primaryContainer: .white, background: Color(rgbHex: 0x0A84FF), surface: Color(rgbHex: 0x0A84FF), surfaceContainer: Color(rgbHex: 0x0A84FF), onSurface: .white, onSurfaceVariant: .white.opacity(0.85), outline: .white.opacity(0.25))
                                : palette,
                            isUser: isUser,
                            isStreaming: isStreamingLast,
                            messageId: message.id.uuidString
                        )
                        .id(node.selectIndex)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .offset(x: 18 * branchDirection)),
                            removal: .opacity.combined(with: .offset(x: -18 * branchDirection))
                        ))
                        .animation(.spring(response: 0.28, dampingFraction: 0.84), value: node.selectIndex)
                    }
                }
                .padding(.horizontal, useBubble ? 16 : 4)
                .padding(.vertical, useBubble ? 12 : 6)
                .background {
                    if useBubble {
                        if isMessengerUser {
                            bubbleShape.fill(Color(rgbHex: 0x0A84FF))
                        } else {
                            Color.clear
                                .adaptiveGlassSurface(in: bubbleShape, kind: .chatBubble, display: display)
                        }
                    }
                }
                .offset(x: swipeDragX)
                .scaleEffect(abs(swipeDragX) > 2 ? (1.0 - min(0.02, abs(swipeDragX) / 2400.0)) : 1.0)
                .overlay(alignment: swipeDragX < 0 ? .trailing : .leading) {
                    if !isUser && node.messages.count > 1 && abs(swipeDragX) > 14 {
                        Image(systemName: swipeDragX < 0 ? "chevron.right" : "chevron.left")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white.opacity(swipeThresholdCrossed ? 1.0 : 0.55))
                            .frame(width: 24, height: 24)
                            .background(Color.black, in: Circle())
                            .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                            .offset(x: swipeDragX < 0 ? 32 : -32)
                            .opacity(min(1.0, Double(abs(swipeDragX) / 40.0)))
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                        actionsExpanded.toggle()
                    }
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 16)
                        .onChanged { val in
                            guard !isUser && node.messages.count > 1 else { return }
                            guard abs(val.translation.width) > abs(val.translation.height) * 1.25 else { return }
                            // Smooth rubber-band damping tracking finger
                            let damped = val.translation.width * 0.55
                            swipeDragX = max(-68, min(68, damped))
                            let over = abs(val.translation.width) >= 48
                            if over != swipeThresholdCrossed {
                                swipeThresholdCrossed = over
                                if display.enableUIHaptics {
                                    UISelectionFeedbackGenerator().selectionChanged()
                                }
                            }
                        }
                        .onEnded { val in
                            guard !isUser && node.messages.count > 1 else {
                                withAnimation(.spring(response: 0.26, dampingFraction: 0.78)) {
                                    swipeDragX = 0
                                    swipeThresholdCrossed = false
                                }
                                return
                            }
                            let crossed = abs(val.translation.width) > 48 && abs(val.translation.width) > abs(val.translation.height) * 1.25
                            let delta = val.translation.width < 0 ? 1 : -1
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.76)) {
                                swipeDragX = 0
                                swipeThresholdCrossed = false
                            }
                            if crossed {
                                branchDirection = CGFloat(delta)
                                onSwitchBranch(delta)
                            }
                        }
                )
            }

            if display.showTokenUsage, let usage = message.usage, !isUser {
                HStack(spacing: 10) {
                    Label(usage.promptTokens.formatted(), systemImage: "arrow.up")
                    Label(usage.completionTokens.formatted(), systemImage: "arrow.down")
                    if let cached = usage.cachedTokens, cached > 0 {
                        Label("\(cached.formatted())", systemImage: "memorychip")
                    }
                    if let ms = message.generationDurationMs, ms > 0 {
                        let tps = Double(usage.completionTokens) / (Double(ms) / 1000.0)
                        Label(String(format: "%.1f tok/s", tps), systemImage: "bolt.fill")
                    }
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(palette.onSurfaceVariant.opacity(0.62))
                .padding(.horizontal, 4)
            }

            // Action Toolbar (Exact Order: [ContextStack] -> Copy -> Regen -> Edit -> More -> Branch -> Delete -> Fork)
            if shouldShowActions {
                HStack(spacing: 12) {
                    if !isUser && display.showContextStacks && (!message.usedLorebookNames.isEmpty || message.usedMemoryCount > 0) {
                        Button(action: onInspectSources) {
                            Label("\(message.usedLorebookNames.count + message.usedMemoryCount)", systemImage: "square.stack.3d.up.fill")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color(rgbHex: 0x34D399))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color(rgbHex: 0x34D399).opacity(0.14), in: Capsule())
                        }
                    }

                    Button(action: onCopy) { Image(systemName: "doc.on.doc").font(.caption) }

                    if !isUser && isLastAssistantMessage {
                        Button(action: onRegenerate) { Image(systemName: "arrow.clockwise").font(.caption) }
                    }

                    Button(action: onEdit) { Image(systemName: "pencil").font(.caption) }
                    Button(action: onMore) { Image(systemName: "ellipsis").font(.caption) }

                    if node.messages.count > 1 {
                        HStack(spacing: 4) {
                            Button {
                                branchDirection = -1
                                onSwitchBranch(-1)
                            } label: { Image(systemName: "chevron.left").font(.caption2) }
                            RollingCounterText(
                                count: node.selectIndex + 1,
                                font: .caption2.monospacedDigit(),
                                color: palette.onSurfaceVariant,
                                formatter: { "\($0)/\(node.messages.count)" }
                            )
                            Button {
                                branchDirection = 1
                                onSwitchBranch(1)
                            } label: { Image(systemName: "chevron.right").font(.caption2) }
                        }
                    }

                    Button(action: onDelete) { Image(systemName: "trash").font(.caption) }
                    Button(action: onFork) { Image(systemName: "tuningfork").font(.caption) }
                }
                .foregroundStyle(palette.onSurfaceVariant)
                .padding(.horizontal, 6)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .padding(isUser ? .leading : .trailing, 38)
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
    }
}

private enum DomChatEncoderHelper {
    static func exportJSON(_ assistant: AssistantProfile) throws -> String {
        let data = try JSONEncoder().encode(assistant)
        return String(data: data, encoding: .utf8) ?? "{}"
    }
}

private struct CameraCapturePicker: UIViewControllerRepresentable {
    let onImageData: (Data?) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraCapturePicker
        init(parent: CameraCapturePicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let image = info[.originalImage] as? UIImage
            parent.onImageData(image?.jpegData(compressionQuality: 0.9))
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onImageData(nil)
            parent.dismiss()
        }
    }
}
