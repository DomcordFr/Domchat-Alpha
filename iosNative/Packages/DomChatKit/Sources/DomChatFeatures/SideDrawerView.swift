import SwiftUI
import DomChatContracts
import DomChatDesignSystem

public enum DrawerDestination: Sendable {
    case home
    case stats
    case janitorHub
    case characterHub
    case imagine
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
    @FocusState private var searchFocused: Bool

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

    private var timeGreeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<22: return "Good evening"
        default: return "Good night"
        }
    }

    private var filteredConversations: [ConversationSummary] {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return chatService.conversations }
        return chatService.conversations.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
        }
    }

    private enum DateBucket: String, CaseIterable, Identifiable {
        case pinned = "Pinned"
        case today = "Today"
        case yesterday = "Yesterday"
        case previous7Days = "Previous 7 Days"
        case previous30Days = "Previous 30 Days"
        case older = "Older"
        var id: String { rawValue }
    }

    private var groupedConversations: [(bucket: DateBucket, items: [ConversationSummary])] {
        let cal = Calendar.current
        let now = Date()
        var map: [DateBucket: [ConversationSummary]] = [:]
        for conv in filteredConversations {
            let bucket: DateBucket
            if conv.isPinned {
                bucket = .pinned
            } else if cal.isDateInToday(conv.updatedAt) {
                bucket = .today
            } else if cal.isDateInYesterday(conv.updatedAt) {
                bucket = .yesterday
            } else if let d7 = cal.date(byAdding: .day, value: -7, to: now), conv.updatedAt >= d7 {
                bucket = .previous7Days
            } else if let d30 = cal.date(byAdding: .day, value: -30, to: now), conv.updatedAt >= d30 {
                bucket = .previous30Days
            } else {
                bucket = .older
            }
            map[bucket, default: []].append(conv)
        }
        return DateBucket.allCases.compactMap { b in
            guard let list = map[b], !list.isEmpty else { return nil }
            return (b, list)
        }
    }

    public var body: some View {
        VStack(spacing: 10) {
            // 1. Non-Interactive Top User Profile Card (Avatar + Display Name + Greeting(...))
            HStack(spacing: 12) {
                DomChatAvatarView(
                    source: activePersona.avatar,
                    fallbackName: activePersona.name,
                    size: 48,
                    tint: palette.primary
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(activePersona.name)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(timeGreeting)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.62))
                }
                Spacer()
            }
            .padding(12)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))

            // 2. Quick Action Tiles (hidden while typing search query)
            if searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                HStack(spacing: 8) {
                    quickActionCard(title: "Home", icon: "house.fill") {
                        performNav(.home)
                    }
                    quickActionCard(title: "Stats", icon: "chart.bar.fill") {
                        performNav(.stats)
                    }
                    if display.enableJanitorHub {
                        Button {
                            performNav(.janitorHub)
                        } label: {
                            VStack(spacing: 5) {
                                DomChatSvgIconView(slug: "janitorai", size: 17, color: .white)
                                Text("Janitor")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.white.opacity(0.75))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)
                    }
                    quickActionCard(title: "Characters", icon: "person.2.fill") {
                        performNav(.characterHub)
                    }
                }
            }

            // 3. Search Capsule
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.55))
                TextField("Search conversations...", text: $searchQuery)
                    .focused($searchFocused)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .tint(palette.primary)
                    .submitLabel(.search)
                    .onSubmit { DomChatKeyboard.dismiss() }
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 46)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))

            // Deleted Undo Banner
            if let recentDeleted = chatService.deletedHistory.first {
                HStack(spacing: 8) {
                    Text("Deleted \"\(recentDeleted.title.isEmpty ? "Chat" : recentDeleted.title)\"")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.70))
                        .lineLimit(1)
                    Spacer()
                    Button("Undo") {
                        Task { await chatService.restoreDeletedConversation(id: recentDeleted.id) }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(rgbHex: 0x34D399))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
            }

            // 4. Grouped Conversation History (Top-only 44pt fade, footer sits cleanly below list)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    if groupedConversations.isEmpty {
                        VStack(spacing: 6) {
                            Text(searchQuery.isEmpty ? "No conversations yet" : "No Matching Chats")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.white)
                            Text("Start chatting with \(currentAssistant.effectiveChatName) or pick a character.")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.60))
                                .multilineTextAlignment(.center)
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity)
                        .background(Color.black, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                    } else {
                        ForEach(groupedConversations, id: \.bucket.id) { section in
                            Text(section.bucket.rawValue)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white.opacity(0.55))
                                .padding(.horizontal, 10)
                                .padding(.top, 8)
                                .padding(.bottom, 2)

                            ForEach(section.items) { conv in
                                let isSelected = conv.id == chatService.activeConversation.id
                                Button {
                                    DomChatKeyboard.dismiss()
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
                                                .foregroundStyle(Color(rgbHex: 0x34D399))
                                        }
                                        Text(conv.title.isEmpty ? "Untitled Chat" : conv.title)
                                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(isSelected ? Color.white.opacity(0.14) : Color.clear)
                                    )
                                }
                                .buttonStyle(.plain)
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
                                        Label("Edit Title", systemImage: "pencil")
                                    }
                                    Button(role: .destructive) {
                                        haptics.perform(.thud, enabled: display.enableUIHaptics)
                                        Task { await chatService.deleteConversation(id: conv.id) }
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollDismissesKeyboard(.interactively)
            .domChatFadeEdges(topHeight: 44, bottomHeight: 0)

            // 5. Fixed 42pt Bottom Footer: Left [Character Name (LEFT)] + [30pt Avatar (RIGHT)] (NO chevron!) | Right 42pt Gear
            HStack(spacing: 10) {
                Button {
                    DomChatKeyboard.dismiss()
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    onClose()
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(220))
                        onOpenAssistantPicker()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text(currentAssistant.effectiveDisplayName)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.leading, 6)
                        Spacer()
                        DomChatAvatarView(
                            source: currentAssistant.avatar,
                            fallbackName: currentAssistant.effectiveDisplayName,
                            size: 30,
                            tint: palette.primary
                        )
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 42)
                    .background(Color.black, in: Capsule())
                    .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                }
                .buttonStyle(.plain)

                Button {
                    DomChatKeyboard.dismiss()
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    onNavigate(.settings)
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(Color.black, in: Circle())
                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("domchat_settings_button")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(Color.black)
        .overlay(alignment: .trailing) {
            Rectangle().fill(Color.white.opacity(0.12)).frame(width: 0.5)
        }
        .onDisappear { DomChatKeyboard.dismiss() }
        .alert("Edit Title", isPresented: Binding(
            get: { renamingConv != nil },
            set: { if !$0 { renamingConv = nil } }
        )) {
            TextField("Title", text: $renameText)
            Button("Cancel", role: .cancel) { renamingConv = nil }
            Button("Save") {
                DomChatKeyboard.dismiss()
                if let conv = renamingConv {
                    Task { await chatService.renameConversation(id: conv.id, title: renameText) }
                }
                renamingConv = nil
            }
        }
    }

    private func performNav(_ dest: DrawerDestination) {
        DomChatKeyboard.dismiss()
        haptics.perform(.tick, enabled: display.enableUIHaptics)
        onNavigate(dest)
    }

    private func quickActionCard(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                Text(title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }
}
