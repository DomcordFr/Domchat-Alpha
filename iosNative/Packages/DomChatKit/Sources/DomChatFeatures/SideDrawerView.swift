import SwiftUI
import DomChatContracts
import DomChatDesignSystem

public enum DrawerDestination: Sendable {
    case home
    case imagine
    case stats
    case characters
    case settings
}

public struct SideDrawerView: View {
    private let settingsStore: any SettingsStoring
    private let chatService: any ChatServiceProtocol
    private let haptics: any HapticPerforming
    private let palette: DomChatThemePalette
    private let onNavigate: (DrawerDestination) -> Void
    private let onOpenAssistantPicker: () -> Void
    private let onClose: () -> Void

    @State private var searchQuery = ""
    @State private var renamingConv: ConversationSummary? = nil
    @State private var renameText = ""

    public init(
        settingsStore: any SettingsStoring,
        chatService: any ChatServiceProtocol,
        haptics: any HapticPerforming,
        palette: DomChatThemePalette,
        onNavigate: @escaping (DrawerDestination) -> Void,
        onOpenAssistantPicker: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.settingsStore = settingsStore
        self.chatService = chatService
        self.haptics = haptics
        self.palette = palette
        self.onNavigate = onNavigate
        self.onOpenAssistantPicker = onOpenAssistantPicker
        self.onClose = onClose
    }

    private var display: DisplaySetting { settingsStore.displaySetting }
    private var activePersona: UserPersona {
        settingsStore.personas.first(where: { $0.id == display.activePersonaId })
            ?? settingsStore.personas.first
            ?? UserPersona()
    }
    private var currentAssistant: AssistantProfile {
        settingsStore.activeAssistant(for: chatService.activeConversation)
    }

    private var filteredConversations: [ConversationSummary] {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return chatService.conversations }
        return chatService.conversations.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
        }
    }

    public var body: some View {
        VStack(spacing: 12) {
            // 1. User Persona Header Card
            HStack(spacing: 12) {
                DomChatAvatarView(
                    source: activePersona.avatar,
                    fallbackName: activePersona.name,
                    size: 44,
                    tint: palette.primary
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(activePersona.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.onSurface)
                    Text(activePersona.pronouns.isEmpty ? "Active Persona" : activePersona.pronouns)
                        .font(.caption)
                        .foregroundStyle(palette.onSurfaceVariant)
                }
                Spacer()
            }
            .padding(12)
            .adaptiveGlassSurface(
                in: RoundedRectangle(cornerRadius: DomChatTokens.cardRadius),
                display: display
            )

            // 2. Search Capsule
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(palette.onSurfaceVariant)
                TextField("Search conversations...", text: $searchQuery)
                    .font(.subheadline)
                    .foregroundStyle(palette.onSurface)
                    .tint(palette.primary)
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(palette.onSurfaceVariant)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .adaptiveGlassSurface(
                in: RoundedRectangle(cornerRadius: 14),
                display: display,
                interactive: true
            )

            // 3. Four Quick Action Cards (Liquid Glass border in Liquid Glass, subtle in OLED/Frosted)
            HStack(spacing: 8) {
                quickActionCard(title: "Home", icon: "house.fill") {
                    haptics.perform(.tick, enabled: display.enableUIHaptics)
                    onNavigate(.home)
                }
                quickActionCard(title: "Imagine", icon: "wand.and.stars") {
                    haptics.perform(.tick, enabled: display.enableUIHaptics)
                    onNavigate(.imagine)
                }
                quickActionCard(title: "Stats", icon: "chart.bar.fill") {
                    haptics.perform(.tick, enabled: display.enableUIHaptics)
                    onNavigate(.stats)
                }
                quickActionCard(title: "Chars", icon: "person.2.fill") {
                    haptics.perform(.tick, enabled: display.enableUIHaptics)
                    onNavigate(.characters)
                }
            }

            // 4. Conversations List with adaptive edge dissolve + Deleted Undo Bar
            if let recentDeleted = chatService.deletedHistory.first {
                HStack(spacing: 8) {
                    Text("Deleted \"\(recentDeleted.title.isEmpty ? "Chat" : recentDeleted.title)\"")
                        .font(.caption)
                        .foregroundStyle(palette.onSurfaceVariant)
                        .lineLimit(1)
                    Spacer()
                    Button("Undo") {
                        Task { await chatService.restoreDeletedConversation(id: recentDeleted.id) }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.primary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 12), display: display)
            }

            ScrollView {
                LazyVStack(spacing: 6) {
                    if filteredConversations.isEmpty {
                        VStack(spacing: 6) {
                            Text(searchQuery.isEmpty ? "No Saved Chats Yet" : "No Matching Chats")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(palette.onSurface)
                            Text("Start chatting with \(currentAssistant.effectiveChatName) or pick a character.")
                                .font(.caption)
                                .foregroundStyle(palette.onSurfaceVariant)
                                .multilineTextAlignment(.center)
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity)
                        .adaptiveGlassSurface(
                            in: RoundedRectangle(cornerRadius: 16),
                            display: display
                        )
                    } else {
                        ForEach(filteredConversations) { conv in
                            let isSelected = conv.id == chatService.activeConversation.id
                            Button {
                                haptics.perform(.pop, enabled: display.enableUIHaptics)
                                Task {
                                    await chatService.selectConversation(id: conv.id)
                                    onClose()
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    if conv.isPinned {
                                        Image(systemName: "pin.fill")
                                            .font(.caption2)
                                            .foregroundStyle(palette.primary)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(conv.title.isEmpty ? "Untitled Chat" : conv.title)
                                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                            .foregroundStyle(palette.onSurface)
                                            .lineLimit(1)
                                        Text(conv.updatedAt.formatted(.relative(presentation: .named)))
                                            .font(.caption2)
                                            .foregroundStyle(palette.onSurfaceVariant)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill(isSelected ? palette.primary.opacity(0.16) : Color.clear)
                                )
                            }
                            .contextMenu {
                                Button {
                                    Task { await chatService.togglePin(id: conv.id) }
                                } label: {
                                    Label(conv.isPinned ? "Unpin" : "Pin", systemImage: conv.isPinned ? "pin.slash" : "pin")
                                }
                                Button {
                                    renameText = conv.title
                                    renamingConv = conv
                                } label: {
                                    Label("Rename", systemImage: "pencil")
                                }
                                Button(role: .destructive) {
                                    Task { await chatService.deleteConversation(id: conv.id) }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .adaptiveScrollEdgeDissolve(edgeMaskHeight: 16)

            // 5. Bottom Footer: Settings Gear + Active Assistant Pill
            HStack(spacing: 10) {
                Button {
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    onNavigate(.settings)
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.body.weight(.medium))
                        .foregroundStyle(palette.onSurface)
                        .frame(width: 44, height: 44)
                        .adaptiveGlassSurface(in: Circle(), display: display, interactive: true)
                }

                Button {
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    onOpenAssistantPicker()
                } label: {
                    HStack(spacing: 8) {
                        DomChatAvatarView(
                            source: currentAssistant.avatar,
                            fallbackName: currentAssistant.effectiveDisplayName,
                            size: 28,
                            tint: palette.primary
                        )
                        Text(currentAssistant.effectiveDisplayName)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(palette.onSurface)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption)
                            .foregroundStyle(palette.onSurfaceVariant)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 44)
                    .adaptiveGlassSurface(in: Capsule(), display: display, interactive: true)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(display.uiSurfaceTier == .oled ? Color.black : palette.background.opacity(0.92))
        .alert("Rename Conversation", isPresented: Binding(
            get: { renamingConv != nil },
            set: { if !$0 { renamingConv = nil } }
        )) {
            TextField("Title", text: $renameText)
            Button("Cancel", role: .cancel) { renamingConv = nil }
            Button("Save") {
                if let conv = renamingConv {
                    Task { await chatService.renameConversation(id: conv.id, title: renameText) }
                }
                renamingConv = nil
            }
        }
    }

    private func quickActionCard(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.onSurface)
                Text(title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(palette.onSurfaceVariant)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .adaptiveGlassSurface(
                in: RoundedRectangle(cornerRadius: 12),
                display: display,
                interactive: true,
                subtleBorder: true
            )
        }
    }
}
