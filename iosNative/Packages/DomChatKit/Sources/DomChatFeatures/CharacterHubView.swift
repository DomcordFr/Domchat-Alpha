import SwiftUI
import UniformTypeIdentifiers
import NukeUI
import DomChatContracts
import DomChatDesignSystem

// MARK: - 1. JanitorAI Hub (`SettingJanitorPage`, Spec §6.3)

private enum JanitorHubTopTab: String, CaseIterable, Identifiable {
    case bots = "Bots"
    case creators = "Creators"
    case following = "Following"
    var id: String { rawValue }
}

private enum JanitorCreatorsSubTab: String, CaseIterable, Identifiable {
    case browse = "Browse"
    case blocked = "Blocked"
    var id: String { rawValue }
}

public struct CharacterHubView: View {
    private let hubClient: any CharacterHubFetching
    private let settingsStore: any SettingsStoring
    private let chatService: any ChatServiceProtocol
    private let haptics: any HapticPerforming
    private let onImportedAndStartChat: () -> Void

    @State private var topTab: JanitorHubTopTab = .bots
    @State private var selectedTab: HubBrowseTab = .popular
    @State private var sortOption: HubSortOption = .popular
    @State private var includeNsfw: Bool = true
    @State private var selectedTag: String = ""
    @State private var searchQuery: String = ""
    @State private var creatorsSubTab: JanitorCreatorsSubTab = .browse

    @State private var characters: [HubCharacter] = []
    @State private var page: Int = 1
    @State private var hasMore: Bool = false
    @State private var isLoading: Bool = false
    @State private var isLoadingMore: Bool = false
    @State private var isImportingCharacter: Bool = false
    @State private var lastWasSearch: Bool = false
    @State private var errorMessage: String? = nil

    @State private var selectedDetail: HubCharacter? = nil
    @State private var pendingImportChar: HubCharacter? = nil
    @State private var importOptions = HubImportOptions()
    @State private var creatorProfileToShow: JanitorCreatorProfile? = nil
    @State private var creatorStatusBadge: String? = nil
    @State private var showPrivacySettings = false

    private let quickTags = ["", "Fantasy", "Sci-Fi", "RPG", "Scenario", "OC", "Romance", "Horror"]

    public init(
        hubClient: any CharacterHubFetching,
        settingsStore: any SettingsStoring,
        chatService: any ChatServiceProtocol,
        haptics: any HapticPerforming,
        onImportedAndStartChat: @escaping () -> Void
    ) {
        self.hubClient = hubClient
        self.settingsStore = settingsStore
        self.chatService = chatService
        self.haptics = haptics
        self.onImportedAndStartChat = onImportedAndStartChat
    }

    private var display: DisplaySetting { settingsStore.displaySetting }

    public var body: some View {
        DomChatOneUIScaffold(
            title: "JanitorAI Hub",
            trailing: {
                Button {
                    DomChatKeyboard.dismiss()
                    showPrivacySettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Color.black.opacity(0.75), in: Circle())
                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                }
                .buttonStyle(.plain)
            }
        ) {
            VStack(spacing: 14) {
                if !display.enableJanitorHub {
                    DomChatSettingsGroup {
                        DomChatSettingItem(
                            icon: "eye.slash.fill",
                            title: "JanitorAI Hub Disabled",
                            subtitle: "Enable JanitorAI Hub & Backend in About DomChat.",
                            showDivider: false
                        )
                    }
                    .padding(.horizontal, 16)
                } else {
                    DomChatSegmentedTabs(tabs: JanitorHubTopTab.allCases, selection: $topTab, height: 42, label: { $0.rawValue })
                        .padding(.horizontal, 16)

                    switch topTab {
                    case .bots:
                        botsContent
                    case .creators:
                        creatorsContent
                    case .following:
                        followingContent
                    }
                }
            }
        }
        .task {
            if characters.isEmpty && display.enableJanitorHub {
                await loadCharacters(reset: true)
            }
        }
        .sheet(item: $selectedDetail) { detail in
            JanitorCharacterInspectorSheet(
                detail: detail,
                creatorStatusBadge: creatorStatusBadge,
                privacyMode: display.janitorPrivacyMode,
                isImporting: isImportingCharacter,
                onOpenCreator: { Task { await openCreatorProfile(for: detail) } },
                onConfigureImport: {
                    selectedDetail = nil
                    pendingImportChar = detail
                },
                onQuickImport: { Task { await performImport(detail, options: HubImportOptions()) } }
            )
            .presentationDetents([.fraction(0.92), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(item: $pendingImportChar) { charToImport in
            ImportConfigSheet(
                character: charToImport,
                options: $importOptions,
                onConfirm: {
                    let chosen = charToImport
                    let opts = importOptions
                    pendingImportChar = nil
                    Task { await performImport(chosen, options: opts) }
                }
            )
        }
        .sheet(item: $creatorProfileToShow) { profile in
            CreatorProfileSheet(
                profile: profile,
                settingsStore: settingsStore,
                onSelectBot: { bot in
                    creatorProfileToShow = nil
                    selectedDetail = bot
                }
            )
            .presentationDetents([.fraction(0.88), .large])
        }
        .sheet(isPresented: $showPrivacySettings) {
            JanitorPrivacySettingsSheet(settingsStore: settingsStore)
        }
    }

    // MARK: - Bots Tab

    @ViewBuilder
    private var botsContent: some View {
        DomChatSearchBar(text: $searchQuery, placeholder: "Search characters or paste link...") {
            Task { await handleSearchOrLinkSubmit() }
        }
        .padding(.horizontal, 16)

        // Feed (`Popular` / `Trending` / `Latest`), Sort & NSFW Filters
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(HubBrowseTab.allCases) { feed in
                        Button(feed.displayName) {
                            selectedTab = feed
                            Task { await loadCharacters(reset: true) }
                        }
                    }
                } label: {
                    pillMenuLabel("Feed: \(selectedTab.displayName)", icon: "flame.fill")
                }

                Menu {
                    ForEach(HubSortOption.allCases) { opt in
                        Button(opt.displayName) {
                            sortOption = opt
                            Task { await loadCharacters(reset: true) }
                        }
                    }
                } label: {
                    pillMenuLabel("Sort: \(sortOption.displayName)", icon: "arrow.up.arrow.down")
                }

                Button {
                    includeNsfw.toggle()
                    Task { await loadCharacters(reset: true) }
                } label: {
                    Text(includeNsfw ? "NSFW: On" : "SFW Only")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(includeNsfw ? .black : .white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(includeNsfw ? Color.white : Color.black, in: Capsule())
                        .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                }
                .buttonStyle(.plain)

                ForEach(quickTags, id: \.self) { tag in
                    let selected = selectedTag == tag
                    Button {
                        selectedTag = tag
                        Task { await loadCharacters(reset: true) }
                    } label: {
                        Text(tag.isEmpty ? "All Tags" : tag)
                            .font(.caption.weight(selected ? .bold : .medium))
                            .foregroundStyle(selected ? .black : .white.opacity(0.82))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(selected ? Color.white : Color.black, in: Capsule())
                            .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
        .domChatHorizontalFadeEdges(width: 24)

        if isLoading && characters.isEmpty {
            ProgressView("Loading JanitorAI Hub...")
                .tint(.white)
                .foregroundStyle(.white)
                .padding(.top, 48)
        } else if let errorMessage, characters.isEmpty {
            DomChatSettingsGroup {
                VStack(spacing: 10) {
                    Text(errorMessage).font(.caption).foregroundStyle(.white.opacity(0.75))
                    Button("Retry") { Task { await loadCharacters(reset: true) } }
                        .buttonStyle(.borderedProminent)
                }
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 16)
        } else {
            let blockedNames = Set(display.blockedJanitorCreators.map { $0.name.lowercased() })
            let visibleChars = characters.filter { !blockedNames.contains($0.creator.lowercased()) }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(visibleChars) { char in
                    Button {
                        DomChatKeyboard.dismiss()
                        selectedDetail = char
                        Task { await inspectCreatorState(char) }
                    } label: {
                        janitorPortraitCard(char)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)

            if hasMore {
                Button {
                    Task {
                        if lastWasSearch { await performSearch(reset: false) }
                        else { await loadCharacters(reset: false) }
                    }
                } label: {
                    if isLoadingMore {
                        ProgressView().tint(.white)
                    } else {
                        Text("Load More")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity).frame(height: 44)
                            .background(Color.black, in: Capsule())
                            .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                    }
                }
                .padding(.horizontal, 16)
                .disabled(isLoadingMore)
            }
        }
    }

    private func janitorPortraitCard(_ char: HubCharacter) -> some View {
        Color.white.opacity(0.06)
            .aspectRatio(0.68, contentMode: .fit)
            .overlay {
                if let avatarURL = char.avatarURL, !avatarURL.isEmpty {
                    DomChatLocalImageView(pathOrURL: avatarURL, maxPixelDimension: 520, contentMode: .fill)
                }
            }
            .overlay(alignment: .bottom) {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.42),
                        .init(color: .black.opacity(0.92), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(char.name)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    HStack(spacing: 4) {
                        if char.chatCount > 0 {
                            Text("\(char.chatCount) chats")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.75))
                        } else {
                            Text(char.creator.isEmpty ? "@community" : "@\(char.creator)")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1)
                        }
                        if char.creatorVerified {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(Color(rgbHex: 0x60A5FA))
                        }
                    }

                    if !char.tags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 4) {
                                ForEach(char.tags.prefix(3), id: \.self) { t in
                                    Text(t)
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.85))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.white.opacity(0.16), in: Capsule())
                                }
                            }
                        }
                        .domChatHorizontalFadeEdges(width: 24)
                        .allowsHitTesting(false)
                    }
                }
                .padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5)
            )
    }

    // MARK: - Creators & Following Tabs

    private var creatorsContent: some View {
        VStack(spacing: 12) {
            DomChatSegmentedTabs(tabs: JanitorCreatorsSubTab.allCases, selection: $creatorsSubTab, height: 38, label: { $0.rawValue })
                .padding(.horizontal, 16)

            let list = creatorsSubTab == .browse ? discoveredCreators : display.blockedJanitorCreators
            DomChatSettingsGroup(title: creatorsSubTab == .browse ? "Active Creators (\(list.count))" : "Blocked Creators (\(list.count))") {
                if list.isEmpty {
                    DomChatSettingItem(
                        icon: "person.crop.circle",
                        title: creatorsSubTab == .browse ? "Browse Bots tab first to discover creators" : "No blocked creators",
                        showDivider: false
                    )
                } else {
                    ForEach(Array(list.enumerated()), id: \.element.id) { idx, creator in
                        DomChatSettingItem(
                            title: "@\(creator.name)",
                            subtitle: creator.isVerified ? "Verified Creator" : "Community Creator",
                            showDivider: idx < list.count - 1,
                            action: {
                                if creatorsSubTab == .browse {
                                    Task {
                                        if let p = try? await hubClient.fetchCreatorProfile(creatorId: creator.id, sort: .latest, page: 1) {
                                            creatorProfileToShow = p
                                        }
                                    }
                                }
                            }
                        ) {
                            HStack(spacing: 8) {
                                if creator.isVerified {
                                    Image(systemName: "checkmark.seal.fill")
                                        .foregroundStyle(Color(rgbHex: 0x60A5FA))
                                }
                                if creatorsSubTab == .blocked {
                                    Button("Unblock") {
                                        settingsStore.updateDisplaySetting { d in
                                            d.blockedJanitorCreators.removeAll { $0.id == creator.id }
                                        }
                                    }
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var followingContent: some View {
        DomChatSettingsGroup(title: "Followed Creators (\(display.followedJanitorCreators.count))") {
            if display.followedJanitorCreators.isEmpty {
                DomChatSettingItem(
                    icon: "heart.circle",
                    title: "Not following any creators yet",
                    subtitle: "Tap a creator name on any character card to follow them.",
                    showDivider: false
                )
            } else {
                ForEach(Array(display.followedJanitorCreators.enumerated()), id: \.element.id) { idx, creator in
                    DomChatSettingItem(
                        title: "@\(creator.name)",
                        subtitle: creator.isVerified ? "Verified" : "Following",
                        showDivider: idx < display.followedJanitorCreators.count - 1,
                        action: {
                            Task {
                                if let p = try? await hubClient.fetchCreatorProfile(creatorId: creator.id, sort: .latest, page: 1) {
                                    creatorProfileToShow = p
                                }
                            }
                        }
                    ) {
                        Button("Unfollow") {
                            settingsStore.updateDisplaySetting { d in
                                d.followedJanitorCreators.removeAll { $0.id == creator.id }
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var discoveredCreators: [SavedJanitorCreator] {
        var seen = Set<String>()
        var out: [SavedJanitorCreator] = []
        for c in characters where !c.creator.isEmpty {
            let key = c.creator.lowercased()
            if !seen.contains(key) {
                seen.insert(key)
                out.append(SavedJanitorCreator(
                    id: c.creatorId.isEmpty ? c.creator : c.creatorId,
                    name: c.creator,
                    avatarURL: "",
                    isVerified: c.creatorVerified
                ))
            }
        }
        return out
    }

    private func pillMenuLabel(_ text: String, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.caption2)
            Text(text).font(.caption.weight(.semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.black, in: Capsule())
        .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
    }

    // MARK: - Networking

    private func handleSearchOrLinkSubmit() async {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.contains("janitorai.com") || UUID(uuidString: q) != nil {
            isLoading = true
            defer { isLoading = false }
            do {
                let extracted = try await hubClient.extractCharacter(idOrUrl: q)
                pendingImportChar = extracted
            } catch {
                errorMessage = error.localizedDescription
            }
        } else {
            await performSearch(reset: true)
        }
    }

    private func loadCharacters(reset: Bool) async {
        lastWasSearch = false
        if reset { page = 1; isLoading = true } else { isLoadingMore = true }
        errorMessage = nil
        do {
            let res = try await hubClient.browse(tab: selectedTab, tag: selectedTag.isEmpty ? nil : selectedTag, sort: sortOption, includeNsfw: includeNsfw, page: page)
            if reset { characters = res.items }
            else {
                let existingIds = Set(characters.map(\.id))
                characters.append(contentsOf: res.items.filter { !existingIds.contains($0.id) })
            }
            hasMore = res.hasMore
            page = res.nextPage
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
        isLoadingMore = false
    }

    private func performSearch(reset: Bool) async {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { await loadCharacters(reset: true); return }
        lastWasSearch = true
        if reset { page = 1; isLoading = true } else { isLoadingMore = true }
        errorMessage = nil
        do {
            let res = try await hubClient.search(query: q, sort: sortOption, includeNsfw: includeNsfw, page: page)
            if reset { characters = res.items }
            else {
                let existingIds = Set(characters.map(\.id))
                characters.append(contentsOf: res.items.filter { !existingIds.contains($0.id) })
            }
            hasMore = res.hasMore
            page = res.nextPage
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
        isLoadingMore = false
    }

    private func inspectCreatorState(_ char: HubCharacter) async {
        creatorStatusBadge = nil
        let target = char.creatorId.isEmpty ? char.creator : char.creatorId
        guard !target.isEmpty else { return }
        let status = await hubClient.resolveCreator(rawCreator: target)
        if case .deleted = status { creatorStatusBadge = "Deleted" }
    }

    private func openCreatorProfile(for char: HubCharacter) async {
        let cid = char.creatorId.isEmpty ? char.creator : char.creatorId
        guard !cid.isEmpty else { return }
        if let profile = try? await hubClient.fetchCreatorProfile(creatorId: cid, sort: .latest, page: 1) {
            selectedDetail = nil
            creatorProfileToShow = profile
        }
    }

    private func performImport(_ item: HubCharacter, options: HubImportOptions) async {
        guard !isImportingCharacter else { return }
        isImportingCharacter = true
        defer { isImportingCharacter = false }
        let extracted = (try? await hubClient.extractCharacter(idOrUrl: item.id)) ?? item
        var localAvatarPath: String? = nil
        if options.importAvatar,
           let avatarStr = extracted.avatarURL,
           let url = URL(string: avatarStr),
           let (imgData, _) = try? await URLSession.shared.data(from: url) {
            localAvatarPath = settingsStore.saveLocalAssetImage(data: imgData, folder: "avatars", fileExtension: "jpg")
        }
        let profile = extracted.toAssistantProfile(options: options, localAvatarPath: localAvatarPath)
        settingsStore.assistants.append(profile)
        selectedDetail = nil
        haptics.perform(.success, enabled: display.enableUIHaptics)
        DomChatToastCenter.shared.show("Imported \(profile.effectiveDisplayName)", style: .success)
        if options.startChatImmediately {
            _ = await chatService.createNewConversation(assistantId: profile.id)
            onImportedAndStartChat()
        }
    }
}

// MARK: - 2. Local Character Hub Gallery (`CharacterHubPage`, Spec §6.1)

public enum LocalHubSortOption: String, CaseIterable, Identifiable {
    case recent = "Recent"
    case nameAZ = "Name A-Z"
    case creator = "Creator"
    public var id: String { rawValue }
}

public struct LocalCharacterHubView: View {
    private let settingsStore: any SettingsStoring
    private let chatService: any ChatServiceProtocol
    private let cardCodec: any CharacterCardCodecProtocol
    private let haptics: any HapticPerforming
    private let onSelectAssistantEdit: (UUID) -> Void
    private let onStartChat: () -> Void

    @State private var searchQuery = ""
    @State private var sortOption: LocalHubSortOption = .recent
    @State private var isGridView = true
    @State private var selectedGroup = "All"
    @State private var inspectedAssistant: AssistantProfile? = nil
    @State private var showImportPicker = false
    @State private var newGroupAlert = false
    @State private var newGroupName = ""

    public init(
        settingsStore: any SettingsStoring,
        chatService: any ChatServiceProtocol,
        cardCodec: any CharacterCardCodecProtocol,
        haptics: any HapticPerforming,
        onSelectAssistantEdit: @escaping (UUID) -> Void,
        onStartChat: @escaping () -> Void
    ) {
        self.settingsStore = settingsStore
        self.chatService = chatService
        self.cardCodec = cardCodec
        self.haptics = haptics
        self.onSelectAssistantEdit = onSelectAssistantEdit
        self.onStartChat = onStartChat
    }

    private var groups: [String] {
        var set = ["All"]
        let custom = Set(settingsStore.assistants.compactMap { $0.groupName?.isEmpty == false ? $0.groupName : nil }).sorted()
        set.append(contentsOf: custom)
        return set
    }

    private var visibleAssistants: [AssistantProfile] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let active = settingsStore.assistants.filter { !$0.isDeleted }
        let byGroup = selectedGroup == "All" ? active : active.filter { $0.groupName == selectedGroup }
        let bySearch = q.isEmpty ? byGroup : byGroup.filter {
            $0.effectiveDisplayName.lowercased().contains(q)
                || ($0.creator?.lowercased().contains(q) ?? false)
        }
        switch sortOption {
        case .recent: return bySearch
        case .nameAZ: return bySearch.sorted { $0.effectiveDisplayName.localizedCaseInsensitiveCompare($1.effectiveDisplayName) == .orderedAscending }
        case .creator: return bySearch.sorted { ($0.creator ?? "").localizedCaseInsensitiveCompare($1.creator ?? "") == .orderedAscending }
        }
    }

    public var body: some View {
        ZStack(alignment: .bottomTrailing) {
            DomChatOneUIScaffold(
                title: "Characters",
                subtitle: visibleAssistants.count == 1 ? "1 Character" : "\(visibleAssistants.count) Characters",
                trailing: {
                    HStack(spacing: 8) {
                        Button {
                            showImportPicker = true
                        } label: {
                            Image(systemName: "square.and.arrow.down")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.black.opacity(0.75), in: Circle())
                                .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                        }
                        .buttonStyle(.plain)

                        Button {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                                isGridView.toggle()
                            }
                        } label: {
                            Image(systemName: isGridView ? "list.bullet" : "square.grid.2x2")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.black.opacity(0.75), in: Circle())
                                .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                        }
                        .buttonStyle(.plain)
                    }
                }
            ) {
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        DomChatSearchBar(text: $searchQuery, placeholder: "Search by character or creator...")
                        Menu {
                            ForEach(LocalHubSortOption.allCases) { opt in
                                Button(opt.rawValue) { sortOption = opt }
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 46, height: 46)
                                .background(Color.black, in: Circle())
                                .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                        }
                    }
                    .padding(.horizontal, 16)

                    // Group tabs
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(groups, id: \.self) { g in
                                let selected = g == selectedGroup
                                Button {
                                    selectedGroup = g
                                } label: {
                                    Text(g)
                                        .font(.caption.weight(selected ? .bold : .medium))
                                        .foregroundStyle(selected ? .black : .white.opacity(0.75))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(selected ? Color.white : Color.black, in: Capsule())
                                        .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    if isGridView {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            ForEach(visibleAssistants) { assistant in
                                Button {
                                    DomChatKeyboard.dismiss()
                                    inspectedAssistant = assistant
                                } label: {
                                    portraitCard(assistant)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    } else {
                        LazyVStack(spacing: 8) {
                            ForEach(visibleAssistants) { assistant in
                                Button {
                                    DomChatKeyboard.dismiss()
                                    inspectedAssistant = assistant
                                } label: {
                                    listRow(assistant)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 76)
            }

            // Bottom-Right Floating + New Character FAB (56pt)
            Button {
                DomChatKeyboard.dismiss()
                let created = AssistantProfile(name: "New Character")
                settingsStore.assistants.append(created)
                haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                onSelectAssistantEdit(created.id)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 56, height: 56)
                    .background(Color.white, in: Circle())
                    .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .padding(20)
        }
        .sheet(item: $inspectedAssistant) { assistant in
            CharacterInspectorSheet(
                assistant: assistant,
                settingsStore: settingsStore,
                haptics: haptics,
                onStartChat: { chosen in
                    Task {
                        _ = await chatService.createNewConversation(assistantId: chosen.id)
                        onStartChat()
                    }
                },
                onEdit: { chosen in onSelectAssistantEdit(chosen.id) },
                onExport: { chosen in
                    if let json = try? cardCodec.exportCharacterCardV2JSON(chosen) {
                        UIPasteboard.general.string = json
                        DomChatToastCenter.shared.show("Copied V2 JSON card", style: .success)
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
                onClose: { inspectedAssistant = nil }
            )
            .presentationDetents([.fraction(0.92), .large])
            .presentationDragIndicator(.hidden)
        }
        .fileImporter(isPresented: $showImportPicker, allowedContentTypes: [.png, .json], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                let parsed = try cardCodec.parseCharacterCard(data: data, fileName: url.lastPathComponent)
                var profile = parsed.assistant
                if let imgData = parsed.avatarImageData,
                   let path = settingsStore.saveLocalAssetImage(data: imgData, folder: "avatars", fileExtension: "png") {
                    profile.avatar = .file(path: path)
                }
                var notes: [String] = []
                if let lb = parsed.embeddedLorebook {
                    if let existing = settingsStore.lorebooks.first(where: { $0.name.caseInsensitiveCompare(lb.name) == .orderedSame }) {
                        profile.enabledLorebookIds = [existing.id]
                    } else {
                        settingsStore.lorebooks.append(lb)
                        profile.enabledLorebookIds = [lb.id]
                        notes.append("1 lorebook")
                    }
                } else {
                    profile.enabledLorebookIds = []
                }
                if !parsed.embeddedRegexes.isEmpty {
                    let existingKeys = Set(settingsStore.globalRegexes.map { $0.id })
                    let fresh = parsed.embeddedRegexes.filter { !existingKeys.contains($0.id) }
                    if !fresh.isEmpty {
                        settingsStore.globalRegexes.append(contentsOf: fresh)
                        notes.append("\(fresh.count) regex")
                    }
                }
                settingsStore.assistants.append(profile)
                haptics.perform(.success, enabled: settingsStore.displaySetting.enableUIHaptics)
                let suffix = notes.isEmpty ? "" : " (+\(notes.joined(separator: ", ")))"
                DomChatToastCenter.shared.show("Imported \(profile.effectiveDisplayName)\(suffix)", style: .success)
            } catch {
                haptics.perform(.error, enabled: settingsStore.displaySetting.enableUIHaptics)
                DomChatToastCenter.shared.show("Import failed: \(error.localizedDescription)", style: .error)
            }
        }
    }

    private func portraitCard(_ assistant: AssistantProfile) -> some View {
        Color.white.opacity(0.06)
            .aspectRatio(0.68, contentMode: .fit)
            .overlay(alignment: .top) {
                switch assistant.avatar {
                case .asset(let name):
                    Image(name, bundle: .main)
                        .resizable()
                        .scaledToFill()
                case .file(let path):
                    DomChatLocalImageView(pathOrURL: path, maxPixelDimension: 520, contentMode: .fill)
                default:
                    Text(String(assistant.effectiveDisplayName.prefix(1)).uppercased())
                        .font(.system(size: 46, weight: .bold))
                        .foregroundStyle(.white.opacity(0.28))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .overlay(alignment: .bottom) {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.42),
                        .init(color: .black.opacity(0.90), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(assistant.effectiveDisplayName)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if !assistant.tags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 4) {
                                ForEach(assistant.tags.prefix(3), id: \.self) { t in
                                    Text(t)
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.85))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.white.opacity(0.16), in: Capsule())
                                }
                            }
                        }
                        .domChatHorizontalFadeEdges(width: 24)
                        .allowsHitTesting(false)
                    }
                }
                .padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
    }

    private func listRow(_ assistant: AssistantProfile) -> some View {
        HStack(spacing: 12) {
            DomChatAvatarView(source: assistant.avatar, fallbackName: assistant.effectiveDisplayName, size: 48, cornerRadius: 12)
            VStack(alignment: .leading, spacing: 2) {
                Text(assistant.effectiveDisplayName)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                if let c = assistant.creator, !c.isEmpty {
                    Text("by \(c)").font(.caption2).foregroundStyle(.white.opacity(0.55))
                }
                Text((1 + assistant.alternateGreetings.count) == 1 ? "1 greeting" : "\(1 + assistant.alternateGreetings.count) greetings")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.45))
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.white.opacity(0.35))
        }
        .padding(10)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
    }
}

// MARK: - Supporting Sheets

private struct JanitorCharacterInspectorSheet: View {
    let detail: HubCharacter
    let creatorStatusBadge: String?
    let privacyMode: Bool
    let isImporting: Bool
    let onOpenCreator: () -> Void
    let onConfigureImport: () -> Void
    let onQuickImport: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let urlStr = detail.avatarURL, !urlStr.isEmpty {
                        DomChatLocalImageView(pathOrURL: urlStr, maxPixelDimension: 1024, contentMode: .fill)
                            .frame(maxWidth: .infinity)
                            .frame(height: 300)
                            .clipped()
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        Text(detail.name).font(.system(size: 26, weight: .bold)).foregroundStyle(.white)
                        if !detail.creator.isEmpty && !privacyMode {
                            Button(action: onOpenCreator) {
                                Text("Created by @\(detail.creator) >")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.78))
                            }
                        }
                        HStack(spacing: 10) {
                            Button(action: onQuickImport) {
                                Text(isImporting ? "Importing..." : "Import to Character Hub")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.black)
                                    .frame(maxWidth: .infinity).frame(height: 46)
                                    .background(Color.white, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(isImporting)

                            Button("Configure", action: onConfigureImport)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .frame(height: 46)
                                .background(Color.black, in: Capsule())
                                .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                                .buttonStyle(.plain)
                        }
                        Text(detail.bio.isEmpty ? detail.description : detail.bio)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.86))
                    }
                    .padding(20)
                }
            }

            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Color.black.opacity(0.65), in: Circle())
            }
            .padding(16)
        }
    }
}

private struct ImportConfigSheet: View {
    let character: HubCharacter
    @Binding var options: HubImportOptions
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Import Configuration", subtitle: character.name, onClose: { dismiss() })
            ScrollView {
                VStack(spacing: 14) {
                    DomChatSettingsGroup {
                        DomChatSettingItem(title: "Import First Greeting") { DomChatGlassSwitch(isOn: $options.importGreetings) }
                        DomChatSettingItem(title: "Import Alternate Greetings (\(character.alternateGreetings.count))") { DomChatGlassSwitch(isOn: $options.importAlternateGreetings) }
                        DomChatSettingItem(title: "Import Scenario") { DomChatGlassSwitch(isOn: $options.importScenario) }
                        DomChatSettingItem(title: "Import Example Dialogue") { DomChatGlassSwitch(isOn: $options.importExampleDialogue) }
                        DomChatSettingItem(title: "Download & Save Avatar") { DomChatGlassSwitch(isOn: $options.importAvatar) }
                        DomChatSettingItem(title: "Start New Chat Immediately", showDivider: false) { DomChatGlassSwitch(isOn: $options.startChatImmediately) }
                    }
                }
                .padding(16)
            }
            Button("Import", action: onConfirm)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity).frame(height: 46)
                .background(Color.white, in: Capsule())
                .padding(16)
        }
        .background(Color.black.ignoresSafeArea())
    }
}

private struct CreatorProfileSheet: View {
    let profile: JanitorCreatorProfile
    let settingsStore: any SettingsStoring
    let onSelectBot: (HubCharacter) -> Void
    @Environment(\.dismiss) private var dismiss

    private var isFollowed: Bool {
        settingsStore.displaySetting.followedJanitorCreators.contains { $0.id == profile.id || $0.name == profile.name }
    }

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: profile.name, subtitle: "\(profile.botCount) bots · \(profile.followersCount) followers", onClose: { dismiss() })
            ScrollView {
                VStack(spacing: 14) {
                    DomChatSettingsGroup {
                        VStack(alignment: .leading, spacing: 10) {
                            if !profile.aboutMe.isEmpty {
                                Text(profile.aboutMe).font(.subheadline).foregroundStyle(.white.opacity(0.85))
                            }
                            HStack(spacing: 10) {
                                Button(isFollowed ? "Unfollow" : "Follow") {
                                    settingsStore.updateDisplaySetting { d in
                                        if isFollowed {
                                            d.followedJanitorCreators.removeAll { $0.id == profile.id || $0.name == profile.name }
                                        } else {
                                            d.followedJanitorCreators.append(SavedJanitorCreator(id: profile.id, name: profile.name, avatarURL: profile.avatarURL, isVerified: profile.isVerified))
                                        }
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                Button("Block Creator", role: .destructive) {
                                    settingsStore.updateDisplaySetting { d in
                                        if !d.blockedJanitorCreators.contains(where: { $0.id == profile.id || $0.name == profile.name }) {
                                            d.blockedJanitorCreators.append(SavedJanitorCreator(id: profile.id, name: profile.name, avatarURL: profile.avatarURL, isVerified: profile.isVerified))
                                        }
                                    }
                                    dismiss()
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(14)
                    }

                    DomChatSettingsGroup(title: "Published Bots (\(profile.bots.count))") {
                        ForEach(Array(profile.bots.enumerated()), id: \.element.id) { idx, bot in
                            DomChatSettingItem(
                                title: bot.name,
                                subtitle: "\(bot.totalTokens) tokens",
                                showDivider: idx < profile.bots.count - 1,
                                action: { onSelectBot(bot) }
                            )
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(Color.black.ignoresSafeArea())
    }
}

private struct JanitorPrivacySettingsSheet: View {
    let settingsStore: any SettingsStoring
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Hub Settings", subtitle: "Privacy & creator moderation", onClose: { dismiss() })
            ScrollView {
                VStack(spacing: 14) {
                    DomChatSettingsGroup {
                        DomChatSettingItem(title: "Enable JanitorAI Hub") {
                            DomChatGlassSwitch(isOn: Binding(
                                get: { settingsStore.displaySetting.enableJanitorHub },
                                set: { v in settingsStore.updateDisplaySetting { $0.enableJanitorHub = v } }
                            ))
                        }
                        DomChatSettingItem(title: "Hide Explicit Creator Links", showDivider: false) {
                            DomChatGlassSwitch(isOn: Binding(
                                get: { settingsStore.displaySetting.janitorPrivacyMode },
                                set: { v in settingsStore.updateDisplaySetting { $0.janitorPrivacyMode = v } }
                            ))
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(Color.black.ignoresSafeArea())
    }
}
