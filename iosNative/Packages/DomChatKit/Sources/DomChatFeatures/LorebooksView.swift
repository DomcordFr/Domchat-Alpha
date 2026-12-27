import SwiftUI
import UniformTypeIdentifiers
import DomChatContracts
import DomChatDesignSystem

public struct LorebooksView: View {
    private let settingsStore: any SettingsStoring
    private let lorebookCodec: any LorebookCodecProtocol
    private let haptics: any HapticPerforming

    @State private var showImporter = false
    @State private var selectedLorebookId: UUID? = nil
    @State private var errorMessage: String? = nil
    @State private var lorebookPendingDelete: Lorebook? = nil
    @State private var searchQuery = ""

    public init(
        settingsStore: any SettingsStoring,
        lorebookCodec: any LorebookCodecProtocol,
        haptics: any HapticPerforming,
        initialLorebookId: UUID? = nil
    ) {
        self.settingsStore = settingsStore
        self.lorebookCodec = lorebookCodec
        self.haptics = haptics
        self._selectedLorebookId = State(initialValue: initialLorebookId)
    }

    public var body: some View {
        ZStack(alignment: .bottomTrailing) {
            DomChatOneUIScaffold(title: "Lorebooks") {
                VStack(spacing: 14) {
                    if let errorMessage {
                        DomChatSettingsGroup {
                            DomChatSettingItem(icon: "exclamationmark.triangle.fill", iconColor: .red, title: errorMessage, showDivider: false)
                        }
                        .padding(.horizontal, 16)
                    }

                    DomChatSearchBar(text: $searchQuery, placeholder: "Search lorebooks...")
                        .padding(.horizontal, 16)

                    let visibleBooks = settingsStore.lorebooks.filter {
                        searchQuery.trimmingCharacters(in: .whitespaces).isEmpty
                            || $0.name.localizedCaseInsensitiveContains(searchQuery)
                            || $0.description.localizedCaseInsensitiveContains(searchQuery)
                    }

                    DomChatSettingsGroup(title: "Installed Lorebooks (\(visibleBooks.count))") {
                        if visibleBooks.isEmpty {
                            DomChatSettingItem(
                                icon: "book.closed.fill",
                                iconColor: .white,
                                title: settingsStore.lorebooks.isEmpty ? "No Lorebooks Installed" : "No Matching Lorebooks",
                                subtitle: "Import SillyTavern World Info (.json) or create a custom lorebook below.",
                                showDivider: false
                            )
                        } else {
                            ForEach(Array(visibleBooks.enumerated()), id: \.element.id) { idx, book in
                                DomChatPhysicsSwipeToDelete(
                                    baseCornerRadius: 12,
                                    onDelete: {
                                        settingsStore.lorebooks.removeAll { $0.id == book.id }
                                    }
                                ) {
                                    DomChatSettingItem(
                                        title: book.name,
                                        subtitle: "\(book.entries.filter(\.enabled).count)/\(book.entries.count) active · \(book.tokenBudget == 0 ? "Unlimited" : "Budget \(book.tokenBudget)")",
                                        showDivider: false,
                                        action: { selectedLorebookId = book.id }
                                    ) {
                                        DomChatGlassSwitch(
                                            isOn: Binding(
                                                get: { settingsStore.lorebooks.first(where: { $0.id == book.id })?.enabled ?? book.enabled },
                                                set: { val in
                                                    if let i = settingsStore.lorebooks.firstIndex(where: { $0.id == book.id }) {
                                                        settingsStore.lorebooks[i].enabled = val
                                                    }
                                                }
                                            )
                                        )
                                    }
                                    .background(Color.black)
                                }
                                .contextMenu {
                                    Button("Delete Lorebook", systemImage: "trash", role: .destructive) {
                                        lorebookPendingDelete = book
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .domChatDestructiveConfirm(
                        isPresented: Binding(get: { lorebookPendingDelete != nil }, set: { if !$0 { lorebookPendingDelete = nil } }),
                        title: "Delete Lorebook?",
                        message: "Delete \"\(lorebookPendingDelete?.name ?? "Lorebook")\" and all of its entries?",
                        confirmLabel: "Delete"
                    ) {
                        if let book = lorebookPendingDelete {
                            settingsStore.lorebooks.removeAll { $0.id == book.id }
                        }
                        lorebookPendingDelete = nil
                    }
                }
                .padding(.bottom, 76)
            }

            HStack(spacing: 10) {
                Button {
                    haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                    showImporter = true
                } label: {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.black, in: Circle())
                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                }
                .buttonStyle(.plain)

                Button {
                    let book = Lorebook(
                        name: "New Lorebook",
                        description: "Custom worldbuilding lore",
                        entries: [
                            LorebookEntry(name: "Setting Overview", prompt: "Describe key world rules here.", activationType: .always)
                        ]
                    )
                    settingsStore.lorebooks.append(book)
                    selectedLorebookId = book.id
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(Color.black, in: Circle())
                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
            }
            .padding(20)
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json, .data],
            allowsMultipleSelection: true
        ) { result in
            errorMessage = nil
            do {
                let urls = try result.get()
                var count = 0
                for url in urls {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: url)
                    let book = try lorebookCodec.parseLorebook(data: data, fileName: url.lastPathComponent)
                    settingsStore.lorebooks.append(book)
                    count += 1
                }
                haptics.perform(.success, enabled: settingsStore.displaySetting.enableUIHaptics)
                DomChatToastCenter.shared.show("Imported \(count) lorebook(s)", style: .success)
            } catch {
                errorMessage = error.localizedDescription
                haptics.perform(.error, enabled: settingsStore.displaySetting.enableUIHaptics)
            }
        }
        .sheet(isPresented: Binding(
            get: { selectedLorebookId != nil },
            set: { if !$0 { selectedLorebookId = nil } }
        )) {
            if let bid = selectedLorebookId,
               let fallback = settingsStore.lorebooks.first(where: { $0.id == bid }) {
                LorebookDetailSheet(
                    lorebook: Binding(
                        get: { settingsStore.lorebooks.first(where: { $0.id == bid }) ?? fallback },
                        set: { updated in
                            if let i = settingsStore.lorebooks.firstIndex(where: { $0.id == bid }) {
                                settingsStore.lorebooks[i] = updated
                            }
                        }
                    ),
                    settingsStore: settingsStore,
                    lorebookCodec: lorebookCodec
                )
            }
        }
    }
}

public struct LorebookDetailSheet: View {
    @Binding var lorebook: Lorebook
    let settingsStore: any SettingsStoring
    let lorebookCodec: any LorebookCodecProtocol
    @Environment(\.dismiss) private var dismiss

    @State private var searchEntries = ""
    @State private var editingEntryId: UUID? = nil
    @State private var showLorebookEditor = false
    @State private var showAssistantToggles = false

    public init(lorebook: Binding<Lorebook>, settingsStore: any SettingsStoring, lorebookCodec: any LorebookCodecProtocol) {
        self._lorebook = lorebook
        self.settingsStore = settingsStore
        self.lorebookCodec = lorebookCodec
    }

    private var filteredEntries: [LorebookEntry] {
        let q = searchEntries.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return lorebook.entries }
        return lorebook.entries.filter {
            $0.name.lowercased().contains(q)
                || $0.prompt.lowercased().contains(q)
                || $0.keywords.joined(separator: " ").lowercased().contains(q)
        }
    }

    public var body: some View {
        ZStack(alignment: .bottomTrailing) {
            DomChatOneUIScaffold(
                title: lorebook.name,
                bottomChinHeight: 96,
                trailing: {
                    HStack(spacing: 8) {
                        Button("Edit") { showLorebookEditor = true }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .background(Color.black, in: Capsule())
                            .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                            .buttonStyle(.plain)

                        if let exported = try? lorebookCodec.exportLorebookJSON(lorebook) {
                            ShareLink(item: exported, preview: SharePreview("\(lorebook.name).json")) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 36, height: 36)
                                    .background(Color.black, in: Circle())
                                    .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                            }
                        }

                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36)
                                .background(Color.black, in: Circle())
                                .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
            ) {
                VStack(spacing: 12) {
                    if !lorebook.description.isEmpty {
                        DomChatSettingsGroup {
                            Text(lorebook.description)
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.75))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(14)
                        }
                        .padding(.horizontal, 16)
                    }

                    DomChatSearchBar(text: $searchEntries, placeholder: "Search entries...")
                        .padding(.horizontal, 16)

                    DomChatSettingsGroup(title: "Entries (\(filteredEntries.count))") {
                        ForEach(Array(filteredEntries.enumerated()), id: \.element.id) { idx, entry in
                            DomChatSettingItem(
                                title: entry.name.isEmpty ? "Entry" : entry.name,
                                subtitle: entry.activationType == .always ? "Always Active" : (entry.activationType == .rag ? "RAG Similarity" : entry.keywords.joined(separator: ", ")),
                                showDivider: idx < filteredEntries.count - 1,
                                action: { editingEntryId = entry.id }
                            ) {
                                DomChatGlassSwitch(
                                    isOn: Binding(
                                        get: { lorebook.entries.first(where: { $0.id == entry.id })?.enabled ?? entry.enabled },
                                        set: { val in
                                            if let i = lorebook.entries.firstIndex(where: { $0.id == entry.id }) {
                                                lorebook.entries[i].enabled = val
                                            }
                                        }
                                    )
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 84)
            }

            HStack(spacing: 10) {
                Button {
                    showAssistantToggles = true
                } label: {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.black, in: Circle())
                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                }
                .buttonStyle(.plain)

                    Button {
                        let created = LorebookEntry(name: "New Entry", prompt: "", activationType: .keywords, keywords: ["keyword"])
                        lorebook.entries.append(created)
                        editingEntryId = created.id
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus").font(.system(size: 14, weight: .bold))
                            Text("Add Entry").font(.subheadline.weight(.bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 46)
                        .background(Color.black, in: Capsule())
                        .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
            }
            .padding(20)
        }
        .sheet(isPresented: $showLorebookEditor) {
            LorebookMetadataEditorSheet(lorebook: $lorebook, onClose: { showLorebookEditor = false })
                .presentationDetents([.fraction(0.75), .large])
                .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showAssistantToggles) {
            AssistantLorebookToggleSheet(lorebookId: lorebook.id, settingsStore: settingsStore, onClose: { showAssistantToggles = false })
                .presentationDetents([.fraction(0.65), .large])
                .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: Binding(
            get: { editingEntryId != nil },
            set: { if !$0 { editingEntryId = nil } }
        )) {
            if let eid = editingEntryId,
               let fallback = lorebook.entries.first(where: { $0.id == eid }) {
                LorebookEntryEditorSheet(
                    entry: Binding(
                        get: { lorebook.entries.first(where: { $0.id == eid }) ?? fallback },
                        set: { updated in
                            if let i = lorebook.entries.firstIndex(where: { $0.id == eid }) {
                                lorebook.entries[i] = updated
                            }
                        }
                    ),
                    onDelete: {
                        lorebook.entries.removeAll { $0.id == eid }
                        editingEntryId = nil
                    },
                    onClose: { editingEntryId = nil }
                )
                .presentationDetents([.fraction(0.84), .large])
                .presentationDragIndicator(.hidden)
            }
        }
    }
}

private struct LorebookMetadataEditorSheet: View {
    @Binding var lorebook: Lorebook
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Edit Lorebook", subtitle: "Auto-saved", onClose: onClose)
            ScrollView {
                VStack(spacing: 14) {
                    DomChatSettingsGroup {
                        VStack(alignment: .leading, spacing: 12) {
                            TextField("Lorebook Name", text: $lorebook.name)
                                .padding(10)
                                .foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            TextField("Description", text: $lorebook.description, axis: .vertical)
                                .lineLimit(3...6)
                                .padding(10)
                                .foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            DomChatSlider(
                                value: Binding(get: { Double(lorebook.tokenBudget) }, set: { lorebook.tokenBudget = Int($0.rounded()) }),
                                in: 0...16384,
                                step: 256,
                                label: "Total Token Budget",
                                valueFormatter: { $0 == 0 ? "Unlimited" : "\(Int($0)) tok" }
                            )
                        }
                        .padding(14)
                    }
                }
                .padding(16)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .domChatKeyboardDoneToolbar()
    }
}

private struct AssistantLorebookToggleSheet: View {
    let lorebookId: UUID
    let settingsStore: any SettingsStoring
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Attach to Characters", subtitle: "Select which characters use this lorebook", onClose: onClose)
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(settingsStore.assistants.filter { !$0.isDeleted }) { assistant in
                        HStack(spacing: 12) {
                            DomChatAvatarView(source: assistant.avatar, fallbackName: assistant.effectiveDisplayName, size: 40)
                            Text(assistant.effectiveDisplayName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            DomChatGlassSwitch(
                                isOn: Binding(
                                    get: { settingsStore.assistants.first(where: { $0.id == assistant.id })?.enabledLorebookIds.contains(lorebookId) ?? false },
                                    set: { on in
                                        if let idx = settingsStore.assistants.firstIndex(where: { $0.id == assistant.id }) {
                                            if on { settingsStore.assistants[idx].enabledLorebookIds.insert(lorebookId) }
                                            else { settingsStore.assistants[idx].enabledLorebookIds.remove(lorebookId) }
                                        }
                                    }
                                )
                            )
                        }
                        .padding(12)
                        .background(Color.black, in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                    }
                }
                .padding(16)
            }
        }
        .background(Color.black.ignoresSafeArea())
    }
}

private struct LorebookEntryEditorSheet: View {
    @Binding var entry: LorebookEntry
    let onDelete: () -> Void
    let onClose: () -> Void

    @State private var showAdvancedST = false

    private var primaryKeysText: Binding<String> {
        Binding(
            get: { entry.keywords.joined(separator: ", ") },
            set: { entry.keywords = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty } }
        )
    }

    private var secondaryKeysText: Binding<String> {
        Binding(
            get: { entry.secondaryKeywords.joined(separator: ", ") },
            set: { entry.secondaryKeywords = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty } }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: entry.name.isEmpty ? "Edit Entry" : entry.name, subtitle: "Auto-saved · World Info rule", onClose: onClose)

            ScrollView {
                VStack(spacing: 14) {
                    DomChatSettingsGroup(title: "Content") {
                        VStack(spacing: 10) {
                            TextField("Entry Name", text: $entry.name)
                                .padding(10)
                                .foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            TextField("Prompt Content", text: $entry.prompt, axis: .vertical)
                                .lineLimit(5...12)
                                .padding(10)
                                .foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                        }
                        .padding(14)
                    }

                    DomChatSettingsGroup(title: "Activation Mode") {
                        DomChatSegmentedTabs(
                            tabs: [LorebookActivationType.keywords, .always, .rag],
                            selection: $entry.activationType,
                            height: 38,
                            label: { mode in
                                switch mode {
                                case .keywords: "Keywords"
                                case .always: "Always"
                                case .rag: "RAG"
                                }
                            }
                        )
                        .padding(12)

                        if entry.activationType == .keywords {
                            VStack(spacing: 8) {
                                TextField("Keywords (comma-separated)", text: primaryKeysText)
                                    .padding(10)
                                    .foregroundStyle(.white)
                                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            }
                            .padding(.horizontal, 14)
                            DomChatSettingItem(title: "Match Whole Words") { DomChatGlassSwitch(isOn: $entry.matchWholeWords) }
                            DomChatSettingItem(title: "Case Sensitive") { DomChatGlassSwitch(isOn: $entry.caseSensitive) }
                            DomChatSettingItem(title: "Use Regex", showDivider: false) { DomChatGlassSwitch(isOn: $entry.useRegex) }
                        }
                    }

                    DomChatSettingsGroup(title: "Injection Position & Priority") {
                        Picker("Position", selection: $entry.injectionPosition) {
                            ForEach(LorebookInjectionPosition.allCases, id: \.self) { pos in
                                Text(pos.displayName).tag(pos)
                            }
                        }
                        .padding(12)
                        .tint(.white)

                        if entry.injectionPosition == .atDepth {
                            DomChatSettingItem(title: "Message Role") {
                                Picker("Role", selection: $entry.role) {
                                    Text("System").tag(PresetBlockRole.system)
                                    Text("User").tag(PresetBlockRole.user)
                                    Text("Assistant").tag(PresetBlockRole.assistant)
                                }
                                .labelsHidden()
                                .tint(.white)
                            }
                            Stepper("Injection Depth: \(entry.depth)", value: $entry.depth, in: 0...999)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .foregroundStyle(.white)
                        }
                        Stepper("Scan Depth: \(entry.scanDepth)", value: $entry.scanDepth, in: 1...500)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .foregroundStyle(.white)
                        Stepper("Insertion Order: \(entry.insertionOrder)", value: $entry.insertionOrder, in: 0...1000, step: 10)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .foregroundStyle(.white)
                        Stepper("Sticky Turns: \(entry.sticky)", value: $entry.sticky, in: 0...50)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .foregroundStyle(.white)
                        Stepper("Cooldown Turns: \(entry.cooldown)", value: $entry.cooldown, in: 0...50)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .foregroundStyle(.white)
                        Stepper("Delay Turns: \(entry.delay)", value: $entry.delay, in: 0...100)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .foregroundStyle(.white)
                        DomChatSettingItem(title: "Exclude from Recursion", subtitle: "Ignore matches triggered by other lore entries") {
                            DomChatGlassSwitch(isOn: $entry.excludeRecursion)
                        }
                        DomChatSettingItem(title: "Prevent Further Recursion", subtitle: "Do not trigger other entries from this prompt", showDivider: false) {
                            DomChatGlassSwitch(isOn: $entry.preventRecursion)
                        }
                    }

                    DomChatSettingsGroup(title: "Token Budget") {
                        DomChatSettingItem(title: "Unlimited Entry Budget", showDivider: !entry.unlimitedBudget) {
                            DomChatGlassSwitch(isOn: $entry.unlimitedBudget)
                        }
                        if !entry.unlimitedBudget {
                            DomChatSlider(
                                value: Binding(get: { Double(entry.tokenBudget) }, set: { entry.tokenBudget = Int($0.rounded()) }),
                                in: 0...8192,
                                step: 128,
                                label: "Max Tokens",
                                valueFormatter: { "\(Int($0)) tok" }
                            )
                            .padding(14)
                        }
                    }

                    DomChatSettingsGroup {
                        DomChatSettingItem(
                            title: "Advanced SillyTavern Rules",
                            subtitle: "Probability, secondary keywords & recursion",
                            showDivider: showAdvancedST,
                            action: { withAnimation { showAdvancedST.toggle() } }
                        ) {
                            Image(systemName: showAdvancedST ? "chevron.up" : "chevron.down")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        if showAdvancedST {
                            VStack(spacing: 10) {
                                TextField("Secondary Keywords (comma-separated)", text: secondaryKeysText)
                                    .padding(10)
                                    .foregroundStyle(.white)
                                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                                Picker("Selective Logic", selection: $entry.selectiveLogic) {
                                    ForEach(LorebookSelectiveLogic.allCases, id: \.self) { l in Text(l.displayName).tag(l) }
                                }
                                .tint(.white)
                                DomChatSlider(
                                    value: Binding(get: { Double(entry.probability) }, set: { entry.probability = Int($0.rounded()) }),
                                    in: 0...100,
                                    step: 5,
                                    label: "Trigger Probability",
                                    valueFormatter: { "\(Int($0))%" }
                                )
                                Toggle("Exclude Recursion", isOn: $entry.excludeRecursion).foregroundStyle(.white)
                                Toggle("Prevent Further Recursion", isOn: $entry.preventRecursion).foregroundStyle(.white)
                                Toggle("Delay Until Recursion", isOn: $entry.delayUntilRecursion).foregroundStyle(.white)
                            }
                            .padding(14)
                        }
                    }
                }
                .padding(16)
            }
            .domChatFadeEdges(topHeight: 16, bottomHeight: 84)

            HStack(spacing: 10) {
                Button("Delete") { onDelete() }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 46)
                    .background(Color(rgbHex: 0xE53935), in: Capsule())
                    .buttonStyle(.plain)

                Button("Save", action: onClose)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                    .buttonStyle(.plain)
            }
            .padding(16)
        }
        .background(Color.black.ignoresSafeArea())
        .domChatKeyboardDoneToolbar()
    }
}
