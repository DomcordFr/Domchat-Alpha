import SwiftUI
import DomChatContracts
import DomChatDesignSystem

public struct CharacterHubView: View {
    private let hubClient: any CharacterHubFetching
    private let settingsStore: any SettingsStoring
    private let chatService: any ChatServiceProtocol
    private let haptics: any HapticPerforming
    private let onImportedAndStartChat: () -> Void

    @State private var selectedTab: HubBrowseTab = .trending
    @State private var searchQuery: String = ""
    @State private var characters: [HubCharacter] = []
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil
    @State private var selectedDetail: HubCharacter? = nil
    @State private var page: Int = 1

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

    public var body: some View {
        VStack(spacing: 10) {
            if !settingsStore.displaySetting.enableJanitorHub {
                ContentUnavailableView(
                    "Character Hub Disabled",
                    systemImage: "eye.slash",
                    description: Text("Enable Character Hub in Settings to browse community characters.")
                )
            } else {
                Picker("Tab", selection: $selectedTab) {
                    ForEach(HubBrowseTab.allCases) { tab in
                        Text(tab.displayName).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .onChange(of: selectedTab) { _, _ in
                    page = 1
                    Task { await loadCharacters() }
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
                        Button("Retry") { Task { await loadCharacters() } }
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 12)], spacing: 12) {
                            ForEach(characters) { char in
                                Button {
                                    selectedDetail = char
                                } label: {
                                    hubCard(char)
                                }
                            }
                        }
                        .padding(16)
                    }
                }
            }
        }
        .searchable(text: $searchQuery, prompt: "Search characters...")
        .onSubmit(of: .search) {
            Task { await performSearch() }
        }
        .task {
            if characters.isEmpty && settingsStore.displaySetting.enableJanitorHub {
                await loadCharacters()
            }
        }
        .navigationTitle("Character Hub")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedDetail) { detail in
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let urlStr = detail.avatarURL, let url = URL(string: urlStr) {
                            AsyncImage(url: url) { phase in
                                if case .success(let img) = phase {
                                    img.resizable().scaledToFill()
                                } else {
                                    Color.gray.opacity(0.25)
                                }
                            }
                            .frame(height: 240)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                        }
                        Text(detail.name)
                            .font(.title2.bold())
                        if !detail.creator.isEmpty {
                            Text("by \(detail.creator)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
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
                        Button("Close") { selectedDetail = nil }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Import & Chat") {
                            Task { await importAndStart(detail) }
                        }
                    }
                }
            }
        }
    }

    private func hubCard(_ char: HubCharacter) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let urlStr = char.avatarURL, let url = URL(string: urlStr) {
                        AsyncImage(url: url) { phase in
                            if case .success(let img) = phase {
                                img.resizable().scaledToFill()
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
            Text(char.creator.isEmpty ? "Community" : "@\(char.creator)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(8)
        .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 18), display: settingsStore.displaySetting)
    }

    private func loadCharacters() async {
        isLoading = true
        errorMessage = nil
        do {
            characters = try await hubClient.browse(tab: selectedTab, page: page)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func performSearch() async {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            await loadCharacters()
            return
        }
        isLoading = true
        errorMessage = nil
        do {
            characters = try await hubClient.search(query: q)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func importAndStart(_ item: HubCharacter) async {
        let extracted = (try? await hubClient.extractCharacter(id: item.id)) ?? item
        let profile = extracted.toAssistantProfile()
        settingsStore.assistants.append(profile)
        selectedDetail = nil
        haptics.perform(.success, enabled: settingsStore.displaySetting.enableUIHaptics)
        _ = await chatService.createNewConversation(assistantId: profile.id)
        onImportedAndStartChat()
    }
}
