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
    @State private var pendingDeleteConv: ConversationSummary? = nil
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
    private var dark: Bool { palette.isDark }
    private var borderGrad: LinearGradient {
        dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder
    }

    private var activePersona: UserPersona {
        settingsStore.personas.first(where: { $0.id == display.activePersonaId })
            ?? settingsStore.personas.first
            ?? UserPersona()
    }

    private var currentAssistant: AssistantProfile {
        settingsStore.activeAssistant(for: chatService.activeConversation)
    }

    // 8 time-bucket greetings matching Android ChatDrawer
    private var timeGreeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 0..<4: return "Late night"
        case 4..<6: return "Early morning"
        case 6..<12: return "Good morning"
        case 12..<14: return "Good midday"
        case 14..<17: return "Good afternoon"
        case 17..<21: return "Good evening"
        case 21..<23: return "Good night"
        default: return "Still up late?"
        }
    }

    private func assistant(for id: UUID) -> AssistantProfile? {
        settingsStore.assistants.first(where: { $0.id == id })
    }

    private func truncatedTitle(_ raw: String) -> String {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return "Untitled Chat" }
        let words = clean.split(separator: " ")
        if words.count <= 4 { return clean }
        return words.prefix(4).joined(separator: " ") + "…"
    }

    private var filteredConversations: [ConversationSummary] {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return chatService.conversations }
        return chatService.conversations.filter { conv in
            conv.title.localizedCaseInsensitiveContains(trimmed)
                || (assistant(for: conv.assistantId)?.effectiveDisplayName.localizedCaseInsensitiveContains(trimmed) ?? false)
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
            // 1. User Profile Card
            HStack(spacing: 12) {
                DomChatAvatarView(
                    source: activePersona.avatar,
                    fallbackName: activePersona.name,
                    size: 46,
                    tint: palette.primary
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(activePersona.name)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(palette.onSurface)
                        .lineLimit(1)
                    Text(timeGreeting)
                        .font(.caption)
                        .foregroundStyle(palette.onSurfaceVariant)
                }
                Spacer()
            }
            .padding(12)
            .background(dark ? Color.black : palette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(borderGrad, lineWidth: 0.5))

            // 2. Stacked 4 Quick Action Rows (Exact 1:1 match to Android `DomChatDrawerQuickAction.kt`)
            if searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                VStack(spacing: 4) {
                    quickActionRow(title: "Home", icon: "house.fill") { performNav(.home) }
                    quickActionRow(title: "Statistics", icon: "chart.bar.fill") { performNav(.stats) }
                    if display.enableJanitorHub {
                        Button {
                            performNav(.janitorHub)
                        } label: {
                            HStack(spacing: 16) {
                                DomChatSvgIconView(slug: "janitorai", size: 22, color: dark ? Color(rgbHex: 0xF2F2F7) : palette.onSurfaceVariant)
                                    .frame(width: 24, height: 24)
                                Text("JanitorAI Hub")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundStyle(dark ? Color(rgbHex: 0xF2F2F7) : palette.onSurface)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .background(dark ? Color.black : palette.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(borderGrad, lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)
                    }
                    quickActionRow(title: "Character Hub", icon: "person.2.fill") { performNav(.characterHub) }
                }
            }

            // 3. Search Bar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(palette.onSurfaceVariant)
                TextField("Search conversations...", text: $searchQuery)
                    .focused($searchFocused)
                    .font(.subheadline)
                    .foregroundStyle(palette.onSurface)
                    .tint(palette.primary)
                    .submitLabel(.search)
                    .onSubmit { DomChatKeyboard.dismiss() }
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(palette.onSurfaceVariant)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 46)
            .background(dark ? Color.black : palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(borderGrad, lineWidth: 0.5))

            // Undo Delete Banner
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
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.black, in: Capsule())
                    .overlay(Capsule().strokeBorder(borderGrad, lineWidth: 0.5))
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(dark ? Color.black : palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(borderGrad, lineWidth: 0.5))
            }

            // 4. Grouped 72pt Conversation Cards with Faded Character Portraits
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    if groupedConversations.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "bubble.left.and.bubble.right")
                                .font(.title2)
                                .foregroundStyle(palette.onSurfaceVariant.opacity(0.6))
                            Text(searchQuery.isEmpty ? "No conversations yet" : "No Matching Chats")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.onSurface)
                            Text("Start chatting with \(currentAssistant.effectiveChatName) or pick a character.")
                                .font(.caption)
                                .foregroundStyle(palette.onSurfaceVariant)
                                .multilineTextAlignment(.center)
                        }
                        .padding(22)
                        .frame(maxWidth: .infinity)
                        .background(dark ? Color.black : palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(borderGrad, lineWidth: 0.5))
                    } else {
                        ForEach(groupedConversations, id: \.bucket.id) { section in
                            HStack(spacing: 5) {
                                if section.bucket == .pinned {
                                    Image(systemName: "pin.fill")
                                        .font(.system(size: 10))
                                        .foregroundStyle(Color(rgbHex: 0xFFD60A))
                                }
                                Text(section.bucket.rawValue)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(section.bucket == .pinned ? palette.primary : palette.onSurfaceVariant)
                            }
                            .padding(.horizontal, 10)
                            .padding(.top, 8)
                            .padding(.bottom, 2)

                            ForEach(section.items) { conv in
                                let isSelected = conv.id == chatService.activeConversation.id
                                let owner = assistant(for: conv.assistantId)
                                Button {
                                    DomChatKeyboard.dismiss()
                                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                                    Task {
                                        await chatService.selectConversation(id: conv.id)
                                        onClose()
                                    }
                                } label: {
                                    HStack(spacing: 8) {
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 6) {
                                                if conv.isPinned {
                                                    Image(systemName: "pin.fill")
                                                        .font(.system(size: 10))
                                                        .foregroundStyle(Color(rgbHex: 0xFFD60A))
                                                }
                                                if conv.isFork {
                                                    Image(systemName: "tuningfork")
                                                        .font(.system(size: 10))
                                                        .foregroundStyle(palette.onSurfaceVariant)
                                                }
                                                Text(truncatedTitle(conv.title))
                                                    .font(.subheadline.weight(isSelected ? .semibold : .medium))
                                                    .foregroundStyle(palette.onSurface)
                                                    .lineLimit(1)
                                            }
                                            HStack(spacing: 5) {
                                                if let owner {
                                                    Text(owner.effectiveDisplayName)
                                                        .font(.caption2.weight(.medium))
                                                        .foregroundStyle(palette.onSurfaceVariant)
                                                        .lineLimit(1)
                                                    Text("·")
                                                        .font(.caption2)
                                                        .foregroundStyle(palette.onSurfaceVariant.opacity(0.6))
                                                }
                                                Text(conv.updatedAt.formatted(date: .abbreviated, time: .shortened))
                                                    .font(.caption2)
                                                    .foregroundStyle(palette.onSurfaceVariant.opacity(0.8))
                                                    .lineLimit(1)
                                            }
                                        }
                                        Spacer(minLength: 16)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 12)
                                    .frame(minHeight: 64)
                                    .background(alignment: .trailing) {
                                        if let owner {
                                            Color.clear
                                                .frame(width: 88, height: 64)
                                                .overlay {
                                                    drawerPortraitBackground(owner.avatar)
                                                        .frame(width: 88, height: 64)
                                                }
                                                .clipped()
                                                .mask(
                                                    LinearGradient(
                                                        colors: [.clear, .black.opacity(0.35)],
                                                        startPoint: .leading,
                                                        endPoint: .trailing
                                                    )
                                                )
                                                .allowsHitTesting(false)
                                        }
                                    }
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(isSelected ? (dark ? Color.black : palette.surface) : Color.clear)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(isSelected ? borderGrad : LinearGradient(colors: [.clear], startPoint: .top, endPoint: .bottom), lineWidth: isSelected ? 0.7 : 0)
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
                                    Button {
                                        Task { await chatService.regenerateTitle(for: conv.id) }
                                    } label: {
                                        Label("Regenerate Title", systemImage: "arrow.clockwise")
                                    }
                                    Button(role: .destructive) {
                                        pendingDeleteConv = conv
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

            // 5. Bottom Footer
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
                            .foregroundStyle(palette.onSurface)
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
                    .background(dark ? Color.black : palette.surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(borderGrad, lineWidth: 0.6))
                }
                .buttonStyle(.plain)

                Button {
                    DomChatKeyboard.dismiss()
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    onNavigate(.settings)
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(palette.onSurface)
                        .frame(width: 42, height: 42)
                        .background(dark ? Color.black : palette.surface, in: Circle())
                        .overlay(Circle().strokeBorder(borderGrad, lineWidth: 0.6))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("domchat_settings_button")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(palette.background)
        .overlay(alignment: .trailing) {
            Rectangle().fill(palette.outlineVariant.opacity(0.6)).frame(width: 0.5)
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
        .domChatDestructiveConfirm(
            isPresented: Binding(
                get: { pendingDeleteConv != nil },
                set: { if !$0 { pendingDeleteConv = nil } }
            ),
            title: "Delete Conversation?",
            message: "Delete \"\(pendingDeleteConv?.title ?? "Untitled Chat")\" from your history? You can undo right after.",
            confirmLabel: "Delete"
        ) {
            if let conv = pendingDeleteConv {
                haptics.perform(.thud, enabled: display.enableUIHaptics)
                Task { await chatService.deleteConversation(id: conv.id) }
            }
            pendingDeleteConv = nil
        }
    }

    @ViewBuilder
    private func drawerPortraitBackground(_ avatar: AvatarSource) -> some View {
        switch avatar {
        case .asset(let name):
            Image(name, bundle: .main).resizable().scaledToFill()
        case .file(let path):
            DomChatLocalImageView(pathOrURL: path, maxPixelDimension: 220, contentMode: .fill)
        default:
            Color.clear
        }
    }

    private func performNav(_ dest: DrawerDestination) {
        DomChatKeyboard.dismiss()
        haptics.perform(.tick, enabled: display.enableUIHaptics)
        onNavigate(dest)
    }

    private func quickActionRow(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(dark ? Color(rgbHex: 0xF2F2F7) : palette.onSurfaceVariant)
                    .frame(width: 24, height: 24)
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(dark ? Color(rgbHex: 0xF2F2F7) : palette.onSurface)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(dark ? Color.black : palette.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(borderGrad, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }
}
