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

    @Environment(\.colorScheme) private var colorScheme
    @State private var topTab: JanitorHubTopTab = .bots
    @State private var selectedTab: HubBrowseTab = .popular
    @State private var sortOption: HubSortOption = .popular
    @State private var includeNsfw: Bool = true
    @State private var selectedTag: String = ""
    @State private var searchQuery: String = ""
    @State private var creatorsSubTab: JanitorCreatorsSubTab = .browse
    @State private var creatorSearchQuery: String = ""
    @State private var searchedCreators: [SavedJanitorCreator] = []
    @State private var isSearchingCreators: Bool = false
    @State private var followingBots: [HubCharacter] = []
    @State private var isLoadingFollowing: Bool = false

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
                hubClient: hubClient,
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
                        .foregroundStyle(.white.opacity(includeNsfw ? 1.0 : 0.78))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.black, in: Capsule())
                        .overlay(Capsule().strokeBorder(includeNsfw ? AnyShapeStyle(Color.white.opacity(0.28)) : AnyShapeStyle(DomChatTokens.specularBorderSubtle), lineWidth: includeNsfw ? 0.65 : 0.5))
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
                            .foregroundStyle(.white.opacity(selected ? 1.0 : 0.75))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color.black, in: Capsule())
                            .overlay(Capsule().strokeBorder(selected ? AnyShapeStyle(Color.white.opacity(0.28)) : AnyShapeStyle(DomChatTokens.specularBorderSubtle), lineWidth: selected ? 0.65 : 0.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
        .domChatHorizontalFadeEdges(width: 24)

        if isLoading && characters.isEmpty {
            VStack(spacing: 18) {
                JanitorOrbitalLoader(size: 54)
                    .padding(.top, 16)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(0..<4, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color.white.opacity(0.05))
                            .aspectRatio(0.68, contentMode: .fit)
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                            .domChatShimmerSweep(active: true, peakAlpha: 0.14, duration: 1.5)
                    }
                }
                .padding(.horizontal, 16)
            }
        } else if let errorMessage, characters.isEmpty {
            DomChatSettingsGroup {
                VStack(spacing: 10) {
                    Text(errorMessage).font(.caption).foregroundStyle(.white.opacity(0.75))
                    Button("Retry") { Task { await loadCharacters(reset: true) } }
                        .domChatOledButtonStyle(emphasized: true, compact: false)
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

    private func compactStat(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000.0) }
        if n >= 1_000 { return String(format: "%.1fK", Double(n) / 1_000.0) }
        return "\(n)"
    }

    private func janitorPortraitCard(_ char: HubCharacter) -> some View {
        let cardBg = colorScheme == .dark ? Color.black : Color(rgbHex: 0xF2F2F7)
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return cardBg
            .aspectRatio(0.68, contentMode: .fit)
            .overlay {
                if let avatarURL = char.avatarURL, !avatarURL.isEmpty {
                    GeometryReader { geo in
                        DomChatLocalImageView(pathOrURL: avatarURL, maxPixelDimension: 520, contentMode: .fill)
                            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                            .clipped()
                    }
                }
            }
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.45),
                        .init(color: .black.opacity(0.62), location: 0.72),
                        .init(color: .black.opacity(0.95), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(char.name)
                        .font(.system(size: 13.5, weight: .bold))
                        .lineSpacing(3)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .truncationMode(.tail)

                    HStack(spacing: 8) {
                        if char.chatCount > 0 || char.messageCount > 0 {
                            if char.chatCount > 0 {
                                HStack(spacing: 3) {
                                    Image(systemName: "bubble.left")
                                        .font(.system(size: 10, weight: .medium))
                                    Text(compactStat(char.chatCount))
                                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                                }
                                .foregroundStyle(.white.opacity(0.82))
                            }
                            if char.messageCount > 0 {
                                HStack(spacing: 3) {
                                    Image(systemName: "bubble.left.and.bubble.right")
                                        .font(.system(size: 10, weight: .medium))
                                    Text(compactStat(char.messageCount))
                                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                                }
                                .foregroundStyle(.white.opacity(0.82))
                            }
                        } else {
                            HStack(spacing: 3) {
                                Text(char.creator.isEmpty ? "@community" : "@\(char.creator)")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.78))
                                    .lineLimit(1)
                                if char.creatorVerified {
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(Color(rgbHex: 0x60A5FA))
                                }
                            }
                        }
                    }

                    if !char.tags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 4) {
                                ForEach(char.tags, id: \.self) { t in
                                    Text(t.replacingOccurrences(of: "_", with: " "))
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.92))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.black, in: Capsule())
                                        .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                                }
                            }
                        }
                        .frame(height: 18)
                        .domChatHorizontalFadeEdges(width: 24)
                        .allowsHitTesting(false)
                    }
                }
                .padding(10)
            }
            .overlay(alignment: .topTrailing) {
                if char.isNsfw {
                    Text("NSFW")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Color(rgbHex: 0xE53935), in: Capsule())
                        .padding(8)
                } else {
                    Text("Limited")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(Color(rgbHex: 0x6EE7B7))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Color(rgbHex: 0x0E2C23).opacity(0.92), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color(rgbHex: 0x2DD4BF), lineWidth: 0.6))
                        .padding(8)
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
    }

    // MARK: - Creators & Following Tabs

    private var creatorsContent: some View {
        VStack(spacing: 12) {
            DomChatSegmentedTabs(tabs: JanitorCreatorsSubTab.allCases, selection: $creatorsSubTab, height: 38, label: { $0.rawValue })
                .padding(.horizontal, 16)

            if creatorsSubTab == .browse {
                DomChatSearchBar(text: $creatorSearchQuery, placeholder: "Search creators...") {
                    Task { await runCreatorSearch() }
                }
                .padding(.horizontal, 16)
            }

            let list: [SavedJanitorCreator] = {
                if creatorsSubTab == .blocked { return display.blockedJanitorCreators }
                return creatorSearchQuery.trimmingCharacters(in: .whitespaces).isEmpty ? discoveredCreators : searchedCreators
            }()
            DomChatSettingsGroup(title: creatorsSubTab == .browse ? (isSearchingCreators ? "Searching Creators..." : "Active Creators (\(list.count))") : "Blocked Creators (\(list.count))") {
                if list.isEmpty {
                    DomChatSettingItem(
                        icon: "person.crop.circle",
                        title: creatorsSubTab == .browse ? "Search or browse Bots to discover creators" : "No blocked creators",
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
                                    .domChatOledButtonStyle()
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
        VStack(spacing: 12) {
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
                            .domChatOledButtonStyle()
                        }
                    }
                }
            }
            .padding(.horizontal, 16)

            if !display.followedJanitorCreators.isEmpty {
                HStack {
                    Text(isLoadingFollowing ? "Loading Feed..." : "Recent From Following")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                    Spacer()
                    Button("Refresh") { Task { await loadFollowingFeed() } }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .padding(.horizontal, 16)
                .task {
                    if followingBots.isEmpty { await loadFollowingFeed() }
                }

                if !followingBots.isEmpty {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(followingBots) { char in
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
                }
            }
        }
    }

    private func runCreatorSearch() async {
        let q = creatorSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { searchedCreators = []; return }
        isSearchingCreators = true
        defer { isSearchingCreators = false }
        if let results = try? await hubClient.searchCreators(query: q, page: 1) {
            searchedCreators = results
        }
    }

    private func loadFollowingFeed() async {
        let ids = display.followedJanitorCreators.map(\.id)
        guard !ids.isEmpty else { followingBots = []; return }
        isLoadingFollowing = true
        defer { isLoadingFollowing = false }
        if let res = try? await hubClient.fetchFollowingFeed(creatorIds: ids, page: 1) {
            followingBots = res.items
        }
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
                DomChatToastCenter.shared.show(error.localizedDescription, style: .error)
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
    @State private var actionPopoverAssistant: AssistantProfile? = nil
    @State private var confirmDeleteActionAssistant = false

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
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.up.doc")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Upload")
                                    .font(.caption.weight(.semibold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.black, in: Capsule())
                            .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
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

                    // Group tabs (OLED #000000 + 0.9pt specular rim when selected matching Android CharacterHubPage)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(groups, id: \.self) { g in
                                let selected = g == selectedGroup
                                Button {
                                    selectedGroup = g
                                } label: {
                                    Text(g)
                                        .font(.caption.weight(selected ? .bold : .medium))
                                        .foregroundStyle(.white.opacity(selected ? 1.0 : 0.72))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(Color.black, in: Capsule())
                                        .overlay(
                                            Capsule().strokeBorder(
                                                selected ? AnyShapeStyle(Color.white.opacity(0.28)) : AnyShapeStyle(DomChatTokens.specularBorderSubtle),
                                                lineWidth: selected ? 0.65 : 0.5
                                            )
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                            Button {
                                newGroupName = ""
                                newGroupAlert = true
                            } label: {
                                Label("New", systemImage: "plus")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.78))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(Color.black, in: Capsule())
                                    .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 16)
                    }

                    if isGridView {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            ForEach(visibleAssistants) { assistant in
                                portraitCard(assistant)
                                    .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                    .onTapGesture {
                                        DomChatKeyboard.dismiss()
                                        inspectedAssistant = assistant
                                    }
                                    .onLongPressGesture(minimumDuration: 0.42) {
                                        haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                                        actionPopoverAssistant = assistant
                                    }
                            }
                        }
                        .padding(.horizontal, 16)
                    } else {
                        LazyVStack(spacing: 8) {
                            ForEach(visibleAssistants) { assistant in
                                listRow(assistant)
                                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .onTapGesture {
                                        DomChatKeyboard.dismiss()
                                        inspectedAssistant = assistant
                                    }
                                    .onLongPressGesture(minimumDuration: 0.42) {
                                        haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                                        actionPopoverAssistant = assistant
                                    }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 76)
            }

            // Bottom-Right Floating + New Character FAB (56pt OLED bordered circle)
            Button {
                DomChatKeyboard.dismiss()
                let created = AssistantProfile(name: "New Character")
                settingsStore.assistants.append(created)
                haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                onSelectAssistantEdit(created.id)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(Color.black, in: Circle())
                    .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                    .shadow(color: .black.opacity(0.6), radius: 12, y: 4)
            }
            .buttonStyle(.plain)
            .padding(20)

            if let target = actionPopoverAssistant {
                CharacterActionPopoverOverlay(
                    assistant: target,
                    groups: groups.filter { $0 != "All" },
                    onEdit: {
                        actionPopoverAssistant = nil
                        onSelectAssistantEdit(target.id)
                    },
                    onClone: {
                        var copy = target
                        copy.id = UUID()
                        copy.name = "\(target.name) (Copy)"
                        copy.isDefault = false
                        settingsStore.assistants.append(copy)
                        actionPopoverAssistant = nil
                        DomChatToastCenter.shared.show("Cloned \(target.effectiveDisplayName)", style: .success)
                    },
                    onMoveToGroup: { group in
                        if let idx = settingsStore.assistants.firstIndex(where: { $0.id == target.id }) {
                            settingsStore.assistants[idx].groupName = group
                        }
                        actionPopoverAssistant = nil
                        DomChatToastCenter.shared.show("Moved to \(group ?? "Unassigned")", style: .info)
                    },
                    onExportJSON: {
                        if let json = try? cardCodec.exportCharacterCardV2JSON(target) {
                            UIPasteboard.general.string = json
                            DomChatToastCenter.shared.show("Copied V2 JSON card", style: .success)
                        }
                        actionPopoverAssistant = nil
                    },
                    onDelete: {
                        confirmDeleteActionAssistant = true
                    },
                    onDismiss: {
                        actionPopoverAssistant = nil
                    }
                )
            }
        }
        .domChatDestructiveConfirm(
            isPresented: $confirmDeleteActionAssistant,
            title: "Delete Character?",
            message: actionPopoverAssistant.map { "Delete \"\($0.effectiveDisplayName)\" from your Character Hub?" } ?? "",
            confirmLabel: "Delete"
        ) {
            if let target = actionPopoverAssistant, !target.isDefault {
                settingsStore.assistants.removeAll { $0.id == target.id }
            }
            actionPopoverAssistant = nil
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
        .alert("New Character Group", isPresented: $newGroupAlert) {
            TextField("Group name", text: $newGroupName)
            Button("Cancel", role: .cancel) {}
            Button("Create") {
                let g = newGroupName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !g.isEmpty {
                    selectedGroup = g
                    if let first = visibleAssistants.first,
                       let idx = settingsStore.assistants.firstIndex(where: { $0.id == first.id }),
                       settingsStore.assistants[idx].groupName == nil {
                        settingsStore.assistants[idx].groupName = g
                    }
                    DomChatToastCenter.shared.show("Created group \(g)", style: .success)
                }
            }
        } message: {
            Text("Organize characters into collapsible collections.")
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

    private func stripHTML(_ text: String) -> String {
        text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func portraitCard(_ assistant: AssistantProfile) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Color.black
            .aspectRatio(0.68, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    Group {
                        switch assistant.avatar {
                        case .asset(let name):
                            Image(name, bundle: .main)
                                .resizable()
                                .scaledToFill()
                                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                        case .file(let path):
                            DomChatLocalImageView(pathOrURL: path, maxPixelDimension: 520, contentMode: .fill)
                                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                        default:
                            Text(String(assistant.effectiveDisplayName.prefix(1)).uppercased())
                                .font(.system(size: 46, weight: .bold))
                                .foregroundStyle(.white.opacity(0.28))
                                .frame(width: geo.size.width, height: geo.size.height)
                        }
                    }
                    .clipped()
                }
            }
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.45),
                        .init(color: .black.opacity(0.70), location: 0.72),
                        .init(color: .black.opacity(0.95), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(assistant.effectiveDisplayName)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .truncationMode(.tail)
                    if !assistant.tags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 5) {
                                ForEach(assistant.tags, id: \.self) { t in
                                    Text(t.replacingOccurrences(of: "_", with: " "))
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.92))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.black, in: Capsule())
                                        .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                                }
                            }
                        }
                        .frame(height: 22)
                        .domChatHorizontalFadeEdges(width: 24)
                        .allowsHitTesting(false)
                    }
                }
                .padding(12)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
    }

    private func listRow(_ assistant: AssistantProfile) -> some View {
        HStack(spacing: 12) {
            Color.black
                .frame(width: 48, height: 64)
                .overlay(alignment: .top) {
                    switch assistant.avatar {
                    case .asset(let name):
                        Image(name, bundle: .main)
                            .resizable()
                            .scaledToFill()
                    case .file(let path):
                        DomChatLocalImageView(pathOrURL: path, maxPixelDimension: 180, contentMode: .fill)
                    default:
                        Text(String(assistant.effectiveDisplayName.prefix(1)).uppercased())
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(.white.opacity(0.35))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
            VStack(alignment: .leading, spacing: 3) {
                Text(assistant.effectiveDisplayName)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if let c = assistant.creator, !c.isEmpty {
                    Text("by \(c)").font(.caption2).foregroundStyle(.white.opacity(0.55))
                }
                if let notes = assistant.creatorNotes, !notes.isEmpty {
                    Text(stripHTML(notes))
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.48))
                        .lineLimit(2)
                }
                Text((1 + assistant.alternateGreetings.count) == 1 ? "1 greeting" : "\(1 + assistant.alternateGreetings.count) greetings")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.42))
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.white.opacity(0.35))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
    }
}

private struct CharacterActionPopoverOverlay: View {
    let assistant: AssistantProfile
    let groups: [String]
    let onEdit: () -> Void
    let onClone: () -> Void
    let onMoveToGroup: (String?) -> Void
    let onExportJSON: () -> Void
    let onDelete: () -> Void
    let onDismiss: () -> Void

    @State private var showingExport = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    DomChatAvatarView(source: assistant.avatar, fallbackName: assistant.effectiveDisplayName, size: 42)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(assistant.effectiveDisplayName)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text("Manage groups & character")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.8))
                            .frame(width: 30, height: 30)
                            .background(Color.white.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)
                }

                Spacer().frame(height: 2)

                if showingExport {
                    VStack(spacing: 8) {
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) { showingExport = false }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "chevron.left").font(.caption.bold())
                                Text("Back to Actions").font(.caption.weight(.semibold))
                                Spacer()
                            }
                            .foregroundStyle(.white.opacity(0.75))
                        }
                        .buttonStyle(.plain)

                        actionButton("Copy V2 JSON Card", icon: "doc.on.doc", action: onExportJSON)
                    }
                } else {
                    VStack(spacing: 6) {
                        actionButton("Edit Character", icon: "pencil", action: onEdit)
                        actionButton("Clone (Copy)", icon: "plus.square.on.square", action: onClone)
                        actionButton("Export Card", icon: "square.and.arrow.up") {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) { showingExport = true }
                        }
                        if !groups.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Group")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.55))
                                    .padding(.leading, 4)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        popoverGroupChip("Unassigned", selected: assistant.groupName == nil) {
                                            onMoveToGroup(nil)
                                        }
                                        ForEach(groups, id: \.self) { g in
                                            popoverGroupChip(g, selected: assistant.groupName == g) {
                                                onMoveToGroup(g)
                                            }
                                        }
                                    }
                                }
                                .domChatHorizontalFadeEdges(width: 18)
                            }
                            .padding(.top, 4)
                        }
                        if !assistant.isDefault {
                            actionButton("Delete Character", icon: "trash", tint: Color(rgbHex: 0xE53935), action: onDelete)
                        }
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: 360)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
            .padding(.horizontal, 24)
        }
    }

    private func popoverGroupChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(selected ? .bold : .medium))
                .foregroundStyle(.white.opacity(selected ? 1.0 : 0.72))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.black, in: Capsule())
                .overlay(
                    Capsule().strokeBorder(
                        selected ? AnyShapeStyle(Color.white.opacity(0.28)) : AnyShapeStyle(DomChatTokens.specularBorderSubtle),
                        lineWidth: selected ? 0.65 : 0.5
                    )
                )
        }
        .buttonStyle(.plain)
    }

    private func actionButton(_ title: String, icon: String, tint: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon).frame(width: 20)
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 14).frame(height: 44)
            .background(tint == .white ? Color.white.opacity(0.06) : tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Supporting Sheets

private struct JanitorCharacterInspectorSheet: View {
    let detail: HubCharacter
    let hubClient: any CharacterHubFetching
    let creatorStatusBadge: String?
    let privacyMode: Bool
    let isImporting: Bool
    let onOpenCreator: () -> Void
    let onConfigureImport: () -> Void
    let onQuickImport: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.domChatPalette) private var palette
    @State private var selectedTab: InspectorTab = .notes
    @State private var htmlHeight: CGFloat = 140
    @State private var greetingIndex = 0
    @State private var hydratedDetail: HubCharacter? = nil
    @State private var isExtracting = false

    private var activeDetail: HubCharacter { hydratedDetail ?? detail }

    private enum InspectorTab: String, CaseIterable, Identifiable {
        case notes = "Notes"
        case personality = "Personality"
        case greetings = "Greetings"
        var id: String { rawValue }
    }

    private func compact(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000.0) }
        if n >= 1_000 { return String(format: "%.1fK", Double(n) / 1_000.0) }
        return "\(n)"
    }

    private func tokenBox(_ label: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
            Text(isExtracting && value == 0 ? "—" : compact(value))
                .font(.subheadline.monospacedDigit().weight(.bold))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
        .domChatShimmerSweep(active: isExtracting, peakAlpha: 0.14, duration: 1.4)
    }

    var body: some View {
        let current = activeDetail
        let allGreetings = ([current.firstMessage] + current.alternateGreetings).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let permTok = max(0, (current.systemPrompt.count + (current.scenario?.count ?? 0)) / 4)
        let tempTok = max(0, (current.firstMessage.count + (current.exampleDialogue?.count ?? 0)) / 4)
        let totalTok = current.totalTokens > 0 ? current.totalTokens : (permTok + tempTok)
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let urlStr = current.avatarURL, !urlStr.isEmpty {
                        Color.white.opacity(0.05)
                            .frame(maxWidth: .infinity)
                            .frame(height: 320)
                            .overlay(alignment: .top) {
                                DomChatLocalImageView(pathOrURL: urlStr, maxPixelDimension: 1024, contentMode: .fill)
                            }
                            .clipped()
                            .overlay(alignment: .bottom) {
                                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                                    .frame(height: 110)
                            }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Text(current.name)
                                .font(.system(size: 26, weight: .bold))
                                .foregroundStyle(.white)
                            if current.isNsfw {
                                Text("NSFW")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color(rgbHex: 0xE53935).opacity(0.85), in: Capsule())
                            }
                        }
                        if !current.creator.isEmpty && !privacyMode {
                            Button(action: onOpenCreator) {
                                HStack(spacing: 5) {
                                    Text("Created by @\(current.creator)")
                                    if current.creatorVerified {
                                        Image(systemName: "checkmark.seal.fill").foregroundStyle(Color(rgbHex: 0x60A5FA))
                                    }
                                    if let creatorStatusBadge {
                                        Text(creatorStatusBadge)
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(Color.black, in: Capsule())
                                            .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                                    }
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.80))
                            }
                        }

                        // 3-Box Token Row (Permanent / Temporary / Total Tokens)
                        HStack(spacing: 8) {
                            tokenBox("Permanent", permTok)
                            tokenBox("Temporary", tempTok)
                            tokenBox("Total Tokens", totalTok)
                        }

                        if !current.tags.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(current.tags, id: \.self) { tag in
                                        Text(tag)
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.white.opacity(0.85))
                                            .padding(.horizontal, 9).padding(.vertical, 4)
                                            .background(Color.black, in: Capsule())
                                            .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                                    }
                                }
                            }
                        }

                        HStack(spacing: 10) {
                            Button(action: onQuickImport) {
                                HStack(spacing: 8) {
                                    if isImporting {
                                        OrbitalStatusRing(lineWidth: 1.6, color: .white, duration: 1.0)
                                            .frame(width: 16, height: 16)
                                    }
                                    Text(isImporting ? "Importing..." : "Import to Character Hub")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.white)
                                }
                                .frame(maxWidth: .infinity).frame(height: 46)
                                .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderGradient, lineWidth: 0.7))
                            }
                            .buttonStyle(.plain)
                            .disabled(isImporting)

                            Button("Configure", action: onConfigureImport)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.88))
                                .padding(.horizontal, 16)
                                .frame(height: 46)
                                .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                                .buttonStyle(.plain)
                        }

                        DomChatSegmentedTabs(tabs: InspectorTab.allCases, selection: $selectedTab, height: 38, label: \.rawValue)

                        switch selectedTab {
                        case .notes:
                            let bioText = current.bio.isEmpty ? current.description : current.bio
                            if HtmlBlockDetector.containsRenderableHtml(bioText) {
                                HtmlCardWebView(htmlContent: bioText, isDark: true, measuredHeight: $htmlHeight)
                                    .frame(height: htmlHeight)
                            } else {
                                RoleplayRichTextView(text: bioText.isEmpty ? "No creator notes provided." : bioText, display: DisplaySetting(), palette: .defaultDark)
                            }
                        case .personality:
                            let defText = [current.systemPrompt, current.scenario ?? "", current.exampleDialogue ?? ""].filter { !$0.isEmpty }.joined(separator: "\n\n")
                            if isExtracting && defText.isEmpty {
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color.white.opacity(0.06))
                                    .frame(height: 92)
                                    .domChatShimmerSweep(active: true, peakAlpha: 0.14, duration: 1.4)
                            } else {
                                RoleplayRichTextView(text: defText.isEmpty ? "Definition hidden or empty." : defText, display: DisplaySetting(), palette: .defaultDark)
                            }
                        case .greetings:
                            if isExtracting && allGreetings.isEmpty {
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color.white.opacity(0.06))
                                    .frame(height: 92)
                                    .domChatShimmerSweep(active: true, peakAlpha: 0.14, duration: 1.4)
                            } else if allGreetings.isEmpty {
                                Text("No greetings available.")
                                    .font(.subheadline)
                                    .foregroundStyle(.white.opacity(0.6))
                            } else {
                                let safeIdx = min(greetingIndex, allGreetings.count - 1)
                                VStack(alignment: .leading, spacing: 8) {
                                    if allGreetings.count > 1 {
                                        HStack {
                                            Button {
                                                greetingIndex = (safeIdx - 1 + allGreetings.count) % allGreetings.count
                                            } label: {
                                                Image(systemName: "chevron.left.circle.fill").font(.title3).foregroundStyle(.white.opacity(0.8))
                                            }
                                            Spacer()
                                            Text("Greeting \(safeIdx + 1) of \(allGreetings.count)")
                                                .font(.caption.monospacedDigit().weight(.semibold))
                                                .foregroundStyle(.white.opacity(0.75))
                                            Spacer()
                                            Button {
                                                greetingIndex = (safeIdx + 1) % allGreetings.count
                                            } label: {
                                                Image(systemName: "chevron.right.circle.fill").font(.title3).foregroundStyle(.white.opacity(0.8))
                                            }
                                        }
                                    }
                                    RoleplayRichTextView(text: allGreetings[safeIdx], display: DisplaySetting(), palette: .defaultDark)
                                }
                            }
                        }
                    }
                    .padding(20)
                }
            }
            .task(id: detail.id) {
                guard detail.systemPrompt.isEmpty && detail.firstMessage.isEmpty else { return }
                isExtracting = true
                defer { isExtracting = false }
                if let extracted = try? await hubClient.extractCharacter(idOrUrl: detail.id) {
                    hydratedDetail = extracted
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
                    DomChatSettingsGroup(cornerRadius: 16) {
                        DomChatSettingItem(title: "Import First Greeting", showDivider: false) { DomChatGlassSwitch(isOn: $options.importGreetings) }
                        DomChatSettingItem(title: "Import Alternate Greetings (\(character.alternateGreetings.count))", showDivider: false) { DomChatGlassSwitch(isOn: $options.importAlternateGreetings) }
                        DomChatSettingItem(title: "Import Scenario", showDivider: false) { DomChatGlassSwitch(isOn: $options.importScenario) }
                        DomChatSettingItem(title: "Import Example Dialogue", showDivider: false) { DomChatGlassSwitch(isOn: $options.importExampleDialogue) }
                        DomChatSettingItem(title: "Download & Save Avatar", showDivider: false) { DomChatGlassSwitch(isOn: $options.importAvatar) }
                        DomChatSettingItem(title: "Start New Chat Immediately", showDivider: false) { DomChatGlassSwitch(isOn: $options.startChatImmediately) }
                    }
                }
                .padding(16)
            }
            Button(action: onConfirm) {
                Text("Import")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderGradient, lineWidth: 0.7))
            }
            .buttonStyle(.plain)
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
    @State private var followPulse = 0

    private var isFollowed: Bool {
        settingsStore.displaySetting.followedJanitorCreators.contains { $0.id == profile.id || $0.name == profile.name }
    }

    private func compact(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000.0) }
        if n >= 1_000 { return String(format: "%.1fK", Double(n) / 1_000.0) }
        return "\(n)"
    }

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: profile.name, subtitle: "\(profile.botCount) bots · \(compact(profile.followersCount)) followers", onClose: { dismiss() })
            ScrollView {
                VStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            DomChatLocalImageView(pathOrURL: profile.avatarURL, maxPixelDimension: 200, contentMode: .fill)
                                .frame(width: 56, height: 56)
                                .background(Color.white.opacity(0.06))
                                .clipShape(Circle())
                                .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 5) {
                                    Text("@\(profile.name)")
                                        .font(.headline.weight(.bold))
                                        .foregroundStyle(.white)
                                    if profile.isVerified {
                                        Image(systemName: "checkmark.seal.fill")
                                            .font(.caption)
                                            .foregroundStyle(Color(rgbHex: 0x60A5FA))
                                    }
                                }
                                HStack(spacing: 10) {
                                    Text("\(profile.botCount) bots")
                                    Text("\(compact(profile.followersCount)) followers")
                                }
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.white.opacity(0.62))
                            }
                            Spacer()
                        }

                        if !profile.aboutMe.isEmpty {
                            Text(profile.aboutMe)
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.84))
                        }

                        HStack(spacing: 10) {
                            Button {
                                followPulse &+= 1
                                settingsStore.updateDisplaySetting { d in
                                    if isFollowed {
                                        d.followedJanitorCreators.removeAll { $0.id == profile.id || $0.name == profile.name }
                                    } else {
                                        d.followedJanitorCreators.append(SavedJanitorCreator(id: profile.id, name: profile.name, avatarURL: profile.avatarURL, isVerified: profile.isVerified))
                                    }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    if isFollowed {
                                        AnimatedCheckmarkPath(color: .white, lineWidth: 2.0, duration: 0.42)
                                            .frame(width: 14, height: 14)
                                    } else {
                                        Image(systemName: "person.badge.plus")
                                            .font(.caption.weight(.bold))
                                    }
                                    Text(isFollowed ? "Following" : "Follow")
                                        .font(.subheadline.weight(.bold))
                                }
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity).frame(height: 44)
                                .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(
                                        isFollowed ? AnyShapeStyle(Color.white.opacity(0.28)) : AnyShapeStyle(DomChatTokens.specularBorderSubtle),
                                        lineWidth: isFollowed ? 0.65 : 0.6
                                    )
                                )
                                .specularSweepOnTrigger(followPulse, tint: .white, peakAlpha: 0.18, duration: 0.72)
                            }
                            .buttonStyle(.plain)

                            Button {
                                settingsStore.updateDisplaySetting { d in
                                    if !d.blockedJanitorCreators.contains(where: { $0.id == profile.id || $0.name == profile.name }) {
                                        d.blockedJanitorCreators.append(SavedJanitorCreator(id: profile.id, name: profile.name, avatarURL: profile.avatarURL, isVerified: profile.isVerified))
                                    }
                                }
                                dismiss()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "hand.raised.slash")
                                        .font(.caption.weight(.bold))
                                    Text("Block")
                                        .font(.subheadline.weight(.bold))
                                }
                                .foregroundStyle(Color(rgbHex: 0xFF6B6B))
                                .padding(.horizontal, 18)
                                .frame(height: 44)
                                .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color(rgbHex: 0xE53935).opacity(0.45), lineWidth: 0.6))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                    .background(Color.black, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))

                    if !profile.bots.isEmpty {
                        Text("Published Bots (\(profile.bots.count))")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.75))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 4)

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            ForEach(profile.bots) { bot in
                                let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
                                Button { onSelectBot(bot) } label: {
                                    ZStack(alignment: .bottomLeading) {
                                        Color.black
                                        if let avatarURL = bot.avatarURL, !avatarURL.isEmpty {
                                            GeometryReader { geo in
                                                DomChatLocalImageView(pathOrURL: avatarURL, maxPixelDimension: 420, contentMode: .fill)
                                                    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                                                    .clipped()
                                            }
                                        }
                                        LinearGradient(colors: [.clear, .black.opacity(0.92)], startPoint: .center, endPoint: .bottom)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(bot.name)
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(.white)
                                                .lineLimit(2)
                                            Text("\(compact(bot.totalTokens)) tok")
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(.white.opacity(0.68))
                                        }
                                        .padding(10)
                                    }
                                    .aspectRatio(0.70, contentMode: .fit)
                                    .clipShape(shape)
                                    .overlay(shape.strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                                }
                                .buttonStyle(.plain)
                            }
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
