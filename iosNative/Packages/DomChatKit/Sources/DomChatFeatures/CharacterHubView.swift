import SwiftUI
import NukeUI
import DomChatContracts
import DomChatDesignSystem

public struct CharacterHubView: View {
    private let hubClient: any CharacterHubFetching
    private let settingsStore: any SettingsStoring
    private let chatService: any ChatServiceProtocol
    private let haptics: any HapticPerforming
    private let onImportedAndStartChat: () -> Void

    @State private var selectedTab: HubBrowseTab = .trending
    @State private var sortOption: HubSortOption = .popular
    @State private var includeNsfw: Bool = true
    @State private var selectedTag: String = ""
    @State private var searchQuery: String = ""
    @State private var urlImportInput: String = ""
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
    @State private var showPrivacySettings: Bool = false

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
        VStack(spacing: 10) {
            if !display.enableJanitorHub {
                ContentUnavailableView(
                    "Character Hub Disabled",
                    systemImage: "eye.slash",
                    description: Text("Enable Character Hub in Settings to browse community characters.")
                )
            } else {
                // Direct JanitorAI URL or Bot ID import bar
                HStack(spacing: 8) {
                    TextField("Paste JanitorAI URL or bot UUID...", text: $urlImportInput)
                        .textFieldStyle(.plain)
                        .font(.caption)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    Button("Extract") {
                        Task { await extractFromUrlBar() }
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .disabled(urlImportInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 14), display: display)
                .padding(.horizontal, 16)

                Picker("Tab", selection: $selectedTab) {
                    ForEach(HubBrowseTab.allCases) { tab in
                        Text(tab.displayName).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .onChange(of: selectedTab) { _, _ in
                    page = 1
                    Task { await loadCharacters(reset: true) }
                }

                // Filter Tags + Sort + NSFW
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Menu {
                            ForEach(HubSortOption.allCases) { opt in
                                Button {
                                    sortOption = opt
                                    Task { await loadCharacters(reset: true) }
                                } label: {
                                    if sortOption == opt { Label(opt.displayName, systemImage: "checkmark") }
                                    else { Text(opt.displayName) }
                                }
                            }
                        } label: {
                            Label(sortOption.displayName, systemImage: "arrow.up.arrow.down")
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .adaptiveGlassSurface(in: Capsule(), display: display)
                        }

                        Toggle("NSFW", isOn: $includeNsfw)
                            .toggleStyle(.button)
                            .font(.caption.weight(.medium))
                            .onChange(of: includeNsfw) { _, _ in
                                Task { await loadCharacters(reset: true) }
                            }

                        ForEach(quickTags, id: \.self) { tag in
                            let selected = selectedTag == tag
                            Button(tag.isEmpty ? "All" : tag) {
                                selectedTag = tag
                                Task { await loadCharacters(reset: true) }
                            }
                            .font(.caption.weight(selected ? .bold : .medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                selected ? Color.accentColor.opacity(0.28) : Color.white.opacity(0.08),
                                in: Capsule()
                            )
                        }
                    }
                    .padding(.horizontal, 16)
                }

                if let errorMessage, !characters.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                        Text(errorMessage).font(.caption).lineLimit(2)
                        Spacer()
                        Button("Dismiss") { self.errorMessage = nil }.font(.caption)
                    }
                    .padding(.horizontal, 16)
                }

                if isLoading && characters.isEmpty {
                    Spacer()
                    ProgressView("Loading Character Hub...")
                    Spacer()
                } else if let errorMessage, characters.isEmpty {
                    ContentUnavailableView {
                        Label("Unable to Load Hub", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button("Retry") { Task { await loadCharacters(reset: true) } }
                    }
                } else {
                    let blockedNames = Set(display.blockedJanitorCreators.map { $0.name.lowercased() })
                    let visibleChars = characters.filter { !blockedNames.contains($0.creator.lowercased()) }
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 12)], spacing: 12) {
                            ForEach(visibleChars) { char in
                                Button {
                                    selectedDetail = char
                                    Task { await inspectCreatorState(char) }
                                } label: {
                                    hubCard(char)
                                }
                            }
                        }
                        .padding(16)

                        if hasMore {
                            Button {
                                Task {
                                    if lastWasSearch {
                                        await performSearch(reset: false)
                                    } else {
                                        await loadCharacters(reset: false)
                                    }
                                }
                            } label: {
                                if isLoadingMore {
                                    ProgressView()
                                } else {
                                    Label("Load More Characters", systemImage: "arrow.down.circle")
                                        .font(.subheadline.weight(.semibold))
                                }
                            }
                            .padding(.vertical, 12)
                            .disabled(isLoadingMore)
                        }
                    }
                }
            }
        }
        .searchable(text: $searchQuery, prompt: "Search characters...")
        .onSubmit(of: .search) {
            Task { await performSearch(reset: true) }
        }
        .task {
            if characters.isEmpty && display.enableJanitorHub {
                await loadCharacters(reset: true)
            }
        }
        .navigationTitle("Character Hub")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showPrivacySettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
            }
        }
        .sheet(item: $selectedDetail) { detail in
            CharacterHubDetailSheet(
                detail: detail,
                creatorStatusBadge: creatorStatusBadge,
                privacyMode: display.janitorPrivacyMode,
                isImporting: isImportingCharacter,
                onOpenCreator: {
                    Task { await openCreatorProfile(for: detail) }
                },
                onConfigureImport: {
                    selectedDetail = nil
                    pendingImportChar = detail
                },
                onQuickImport: {
                    Task { await performImport(detail, options: HubImportOptions()) }
                }
            )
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
        }
        .sheet(isPresented: $showPrivacySettings) {
            JanitorPrivacySettingsSheet(settingsStore: settingsStore)
        }
    }

    private func hubCard(_ char: HubCharacter) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let urlStr = char.avatarURL, let url = URL(string: urlStr) {
                        LazyImage(url: url) { state in
                            if let image = state.image {
                                image.resizable().scaledToFill()
                            } else {
                                Color.secondary.opacity(0.2)
                            }
                        }
                    } else {
                        Color.secondary.opacity(0.2)
                    }
                }
                .frame(height: 150)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 14))

                if char.totalTokens > 0 {
                    Text("\(char.totalTokens) tok")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(.black.opacity(0.72), in: Capsule())
                        .padding(6)
                }
            }

            Text(char.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            HStack(spacing: 4) {
                Text(char.creator.isEmpty ? "Community" : "@\(char.creator)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if char.creatorVerified {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.caption2)
                        .foregroundStyle(.blue)
                }
            }
        }
        .padding(8)
        .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 18), display: display)
    }

    private func loadCharacters(reset: Bool) async {
        lastWasSearch = false
        if reset {
            page = 1
            isLoading = true
        } else {
            isLoadingMore = true
        }
        errorMessage = nil
        do {
            let res = try await hubClient.browse(
                tab: selectedTab,
                tag: selectedTag.isEmpty ? nil : selectedTag,
                sort: sortOption,
                includeNsfw: includeNsfw,
                page: page
            )
            if reset {
                characters = res.items
            } else {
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
        guard !q.isEmpty else {
            await loadCharacters(reset: true)
            return
        }
        lastWasSearch = true
        if reset {
            page = 1
            isLoading = true
        } else {
            isLoadingMore = true
        }
        errorMessage = nil
        do {
            let res = try await hubClient.search(query: q, sort: sortOption, includeNsfw: includeNsfw, page: page)
            if reset {
                characters = res.items
            } else {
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

    private func extractFromUrlBar() async {
        let raw = urlImportInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        isLoading = true
        errorMessage = nil
        do {
            let extracted = try await hubClient.extractCharacter(idOrUrl: raw)
            urlImportInput = ""
            pendingImportChar = extracted
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func inspectCreatorState(_ char: HubCharacter) async {
        creatorStatusBadge = nil
        let target = char.creatorId.isEmpty ? char.creator : char.creatorId
        guard !target.isEmpty else { return }
        let status = await hubClient.resolveCreator(rawCreator: target)
        if case .deleted = status {
            creatorStatusBadge = "Deleted"
        }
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
        if options.startChatImmediately {
            _ = await chatService.createNewConversation(assistantId: profile.id)
            onImportedAndStartChat()
        }
    }
}

private struct CharacterHubDetailSheet: View {
    let detail: HubCharacter
    let creatorStatusBadge: String?
    let privacyMode: Bool
    let isImporting: Bool
    let onOpenCreator: () -> Void
    let onConfigureImport: () -> Void
    let onQuickImport: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let urlStr = detail.avatarURL, let url = URL(string: urlStr) {
                        LazyImage(url: url) { state in
                            if let image = state.image {
                                image.resizable().scaledToFill()
                            } else {
                                Color.gray.opacity(0.25)
                            }
                        }
                        .frame(height: 240)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                    Text(detail.name)
                        .font(.title2.bold())
                    HStack(spacing: 8) {
                        if !detail.creator.isEmpty && !privacyMode {
                            Button(action: onOpenCreator) {
                                Text("by @\(detail.creator)")
                                    .font(.subheadline)
                            }
                        }
                        if let creatorStatusBadge {
                            Text(creatorStatusBadge)
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.red, in: Capsule())
                        }
                    }
                    let uniqueTags = Array(Set(detail.tags)).sorted()
                    if !uniqueTags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(uniqueTags, id: \.self) { t in
                                    Text(t)
                                        .font(.caption2)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color.secondary.opacity(0.18), in: Capsule())
                                }
                            }
                        }
                    }
                    Text(detail.bio.isEmpty ? detail.description : detail.bio)
                        .font(.body)
                }
                .padding(16)
            }
            .navigationTitle("Character Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItemGroup(placement: .confirmationAction) {
                    Button("Configure", action: onConfigureImport).disabled(isImporting)
                    Button("Import & Chat", action: onQuickImport).disabled(isImporting)
                }
            }
        }
    }
}

private struct ImportConfigSheet: View {
    let character: HubCharacter
    @Binding var options: HubImportOptions
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Character") {
                    LabeledContent("Name", value: character.name)
                    LabeledContent("Tokens", value: "\(character.totalTokens)")
                }
                Section("Import Options") {
                    Toggle("Import First Greeting", isOn: $options.importGreetings)
                    Toggle("Import Alternate Greetings (\(character.alternateGreetings.count))", isOn: $options.importAlternateGreetings)
                    Toggle("Import Scenario", isOn: $options.importScenario)
                    Toggle("Import Example Dialogue", isOn: $options.importExampleDialogue)
                    Toggle("Download & Save Avatar Locally", isOn: $options.importAvatar)
                    Toggle("Start New Chat Immediately", isOn: $options.startChatImmediately)
                }
            }
            .navigationTitle("Import Configuration")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Import", action: onConfirm) }
            }
        }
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
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        DomChatAvatarView(source: .file(path: profile.avatarURL), fallbackName: profile.name, size: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(profile.name).font(.headline)
                            Text("\(profile.botCount) bots · \(profile.followersCount) followers")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if !profile.aboutMe.isEmpty {
                        Text(profile.aboutMe).font(.subheadline)
                    }
                    Button(isFollowed ? "Unfollow Creator" : "Follow Creator") {
                        settingsStore.updateDisplaySetting { d in
                            if isFollowed {
                                d.followedJanitorCreators.removeAll { $0.id == profile.id || $0.name == profile.name }
                            } else {
                                d.followedJanitorCreators.append(SavedJanitorCreator(
                                    id: profile.id,
                                    name: profile.name,
                                    avatarURL: profile.avatarURL,
                                    isVerified: profile.isVerified
                                ))
                            }
                        }
                    }
                    Button("Block Creator", role: .destructive) {
                        settingsStore.updateDisplaySetting { d in
                            if !d.blockedJanitorCreators.contains(where: { $0.id == profile.id || $0.name == profile.name }) {
                                d.blockedJanitorCreators.append(SavedJanitorCreator(id: profile.id, name: profile.name, avatarURL: profile.avatarURL, isVerified: profile.isVerified))
                            }
                        }
                        dismiss()
                    }
                }
                Section("Published Bots (\(profile.bots.count))") {
                    ForEach(profile.bots) { bot in
                        Button {
                            onSelectBot(bot)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(bot.name).foregroundStyle(.primary)
                                Text("\(bot.totalTokens) tokens")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle(profile.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

private struct JanitorPrivacySettingsSheet: View {
    let settingsStore: any SettingsStoring
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Hub Behavior & Privacy") {
                    Toggle("Enable Character Hub", isOn: Binding(
                        get: { settingsStore.displaySetting.enableJanitorHub },
                        set: { val in settingsStore.updateDisplaySetting { $0.enableJanitorHub = val } }
                    ))
                    Toggle("Hide Explicit Creator Links (Privacy Mode)", isOn: Binding(
                        get: { settingsStore.displaySetting.janitorPrivacyMode },
                        set: { val in settingsStore.updateDisplaySetting { $0.janitorPrivacyMode = val } }
                    ))
                }
                Section("Followed Creators (\(settingsStore.displaySetting.followedJanitorCreators.count))") {
                    ForEach(settingsStore.displaySetting.followedJanitorCreators) { c in
                        Text("@\(c.name)")
                    }
                    .onDelete { offsets in
                        settingsStore.updateDisplaySetting { $0.followedJanitorCreators.remove(atOffsets: offsets) }
                    }
                }
                Section("Blocked Creators (\(settingsStore.displaySetting.blockedJanitorCreators.count))") {
                    ForEach(settingsStore.displaySetting.blockedJanitorCreators) { c in
                        Text("@\(c.name)")
                    }
                    .onDelete { offsets in
                        settingsStore.updateDisplaySetting { $0.blockedJanitorCreators.remove(atOffsets: offsets) }
                    }
                }
            }
            .navigationTitle("Hub Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
