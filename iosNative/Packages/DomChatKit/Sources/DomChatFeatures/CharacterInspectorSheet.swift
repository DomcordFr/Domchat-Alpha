import SwiftUI
import DomChatContracts
import DomChatDesignSystem

private enum InspectorTab: String, CaseIterable, Identifiable {
    case notes = "Notes"
    case personality = "Personality"
    case greetings = "Greetings"
    case lorebooks = "Lorebooks"
    var id: String { rawValue }
}

/// Complete Android-parity Character Inspector Sheet (`92%` max height, `340pt` hero image,
/// `#1E7E34` Start Chat wipe firing `HapticPattern.success` ONLY on animation completion,
/// `Personality` rendering strictly `assistant.systemPrompt`).
public struct CharacterInspectorSheet: View {
    private let assistant: AssistantProfile
    private let settingsStore: any SettingsStoring
    private let haptics: any HapticPerforming
    private let onStartChat: (AssistantProfile) -> Void
    private let onEdit: (AssistantProfile) -> Void
    private let onExport: (AssistantProfile) -> Void
    private let onClone: (AssistantProfile) -> Void
    private let onDelete: (AssistantProfile) -> Void
    private let onOpenCreator: ((String) -> Void)?
    private let onClose: () -> Void

    @State private var activeTab: InspectorTab = .notes
    @State private var startStage: Int = 0 // 0=Idle, 1=Preparing, 2=Emerald Ready + Success Haptic
    @State private var wipeProgress: CGFloat = 0
    @State private var confirmDelete = false
    @State private var zoomImage: String? = nil

    public init(
        assistant: AssistantProfile,
        settingsStore: any SettingsStoring,
        haptics: any HapticPerforming,
        onStartChat: @escaping (AssistantProfile) -> Void,
        onEdit: @escaping (AssistantProfile) -> Void,
        onExport: @escaping (AssistantProfile) -> Void,
        onClone: @escaping (AssistantProfile) -> Void,
        onDelete: @escaping (AssistantProfile) -> Void,
        onOpenCreator: ((String) -> Void)? = nil,
        onClose: @escaping () -> Void
    ) {
        self.assistant = assistant
        self.settingsStore = settingsStore
        self.haptics = haptics
        self.onStartChat = onStartChat
        self.onEdit = onEdit
        self.onExport = onExport
        self.onClone = onClone
        self.onDelete = onDelete
        self.onOpenCreator = onOpenCreator
        self.onClose = onClose
    }

    private var availableTabs: [InspectorTab] {
        var tabs: [InspectorTab] = [.notes, .personality, .greetings]
        if !assistant.enabledLorebookIds.isEmpty {
            tabs.append(.lorebooks)
        }
        return tabs
    }

    private var permTokens: Int {
        max(0, (assistant.systemPrompt.count + (assistant.personality?.count ?? 0) + (assistant.scenario?.count ?? 0)) / 4)
    }

    private var tempTokens: Int {
        max(0, (assistant.firstMessage.count + (assistant.exampleDialogue?.count ?? 0)) / 4)
    }

    public var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // 340pt TopCenter Hero Portrait Stage
                    Color.black
                        .frame(maxWidth: .infinity)
                        .frame(height: 340)
                        .overlay(alignment: .top) {
                            switch assistant.avatar {
                            case .asset(let name):
                                Image(name, bundle: .main)
                                    .resizable()
                                    .scaledToFill()
                            case .file(let path):
                                DomChatLocalImageView(pathOrURL: path, maxPixelDimension: 1024, contentMode: .fill)
                            default:
                                LinearGradient(
                                    colors: [Color.white.opacity(0.14), Color.black],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                .overlay {
                                    Text(String(assistant.effectiveDisplayName.prefix(1)).uppercased())
                                        .font(.system(size: 72, weight: .bold))
                                        .foregroundStyle(.white.opacity(0.35))
                                }
                            }
                        }
                        .clipped()
                        .overlay(alignment: .bottom) {
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: .black.opacity(0.42), location: 0.48),
                                    .init(color: .black.opacity(0.88), location: 0.80),
                                    .init(color: .black, location: 1.0),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: 160)
                            .allowsHitTesting(false)
                        }
                        .overlay(alignment: .top) {
                            Capsule()
                                .fill(Color.white.opacity(0.38))
                                .frame(width: 36, height: 4)
                                .padding(.top, 10)
                                .allowsHitTesting(false)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if case .file(let path) = assistant.avatar {
                                zoomImage = path
                            }
                        }

                    // Body Content (`20pt` H pad)
                    VStack(alignment: .leading, spacing: 14) {
                        Text(assistant.effectiveDisplayName)
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(.white)

                        HStack(spacing: 8) {
                            if let creator = assistant.creator, !creator.isEmpty {
                                Button {
                                    onOpenCreator?(creator)
                                } label: {
                                    HStack(spacing: 4) {
                                        Text("Created by \(creator)")
                                            .font(.caption.weight(.semibold))
                                        Image(systemName: "chevron.right")
                                            .font(.caption2.weight(.bold))
                                    }
                                    .foregroundStyle(.white.opacity(0.80))
                                }
                                .buttonStyle(.plain)
                            }
                            pillBadge((1 + assistant.alternateGreetings.count) == 1 ? "1 greeting" : "\(1 + assistant.alternateGreetings.count) greetings")
                            if let ver = assistant.characterVersion, !ver.isEmpty {
                                pillBadge("v\(ver)")
                            }
                        }

                        // 3-Col Token Stats (`Permanent`, `Temporary`, `Total Tokens`)
                        HStack(spacing: 8) {
                            tokenStatBox("Permanent", "\(permTokens)")
                            tokenStatBox("Temporary", "\(tempTokens)")
                            tokenStatBox("Total Tokens", "\(permTokens + tempTokens)")
                        }

                        if !assistant.tags.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(assistant.tags, id: \.self) { tag in
                                        Text(tag)
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(.white.opacity(0.85))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(Color.white.opacity(0.10), in: Capsule())
                                    }
                                }
                            }
                            .domChatHorizontalFadeEdges(width: 24)
                        }

                        if let notes = assistant.creatorNotes, !notes.isEmpty {
                            Text(notes)
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.68))
                                .lineLimit(3)
                        }

                        // Primary Row (48pt): Start Chat (Emerald Radial Wipe + Completion Success Haptic) + Edit
                        HStack(spacing: 10) {
                            Button {
                                triggerStartChatSequence()
                            } label: {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(Color.white)

                                    if startStage >= 2 {
                                        GeometryReader { geo in
                                            Circle()
                                                .fill(Color(rgbHex: 0x1E7E34))
                                                .frame(width: geo.size.width * 2.4 * wipeProgress, height: geo.size.width * 2.4 * wipeProgress)
                                                .position(x: geo.size.width * 0.38, y: geo.size.height * 0.5)
                                        }
                                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    }

                                    HStack(spacing: 8) {
                                        if startStage == 1 {
                                            OrbitalStatusRing(lineWidth: 1.8, color: .black, duration: 1.0)
                                                .frame(width: 18, height: 18)
                                            Text("Opening Chat...")
                                                .font(.system(size: 15, weight: .bold))
                                                .foregroundStyle(.black)
                                        } else if startStage == 2 {
                                            AnimatedCheckmarkPath(color: .white, lineWidth: 2.3, duration: 0.42)
                                                .frame(width: 18, height: 18)
                                            Text("Let's Go!")
                                                .font(.system(size: 15, weight: .bold))
                                                .foregroundStyle(.white)
                                        } else {
                                            Image(systemName: "bubble.left.fill")
                                                .font(.system(size: 14))
                                                .foregroundStyle(.black)
                                            Text("Start Chat")
                                                .font(.system(size: 15, weight: .bold))
                                                .foregroundStyle(.black)
                                        }
                                    }
                                }
                                .frame(height: 48)
                                .scaleEffect(startStage == 1 ? 0.978 : (startStage == 2 ? 1.015 : 1.0))
                            }
                            .buttonStyle(.plain)
                            .disabled(startStage != 0)

                            Button {
                                onClose()
                                onEdit(assistant)
                            } label: {
                                Image(systemName: "square.and.pencil")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 48, height: 48)
                                    .background(Color.black, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6)
                                    )
                            }
                            .buttonStyle(.plain)
                        }

                        // Secondary Row (40pt): Export | Clone | Delete
                        HStack(spacing: 8) {
                            secondaryBtn("Export", icon: "square.and.arrow.up", tint: .white) {
                                onExport(assistant)
                            }
                            secondaryBtn("Clone", icon: "doc.on.doc", tint: .white) {
                                onClone(assistant)
                            }
                            if !assistant.isDefault {
                                secondaryBtn("Delete", icon: "trash", tint: Color(rgbHex: 0xE53935)) {
                                    confirmDelete = true
                                }
                            }
                        }

                        // 4-Tab Detail Stage
                        DomChatSegmentedTabs(tabs: availableTabs, selection: $activeTab, height: 42, label: { $0.rawValue })
                            .padding(.top, 4)

                        tabContent
                            .padding(.bottom, 28)
                    }
                    .padding(.horizontal, 20)
                }
            }
            .scrollDismissesKeyboard(.interactively)

            Button {
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Color.black.opacity(0.65), in: Circle())
                    .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
            }
            .padding(16)
        }
        .domChatDestructiveConfirm(
            isPresented: $confirmDelete,
            title: "Delete Character?",
            message: "Delete \(assistant.effectiveDisplayName)? This action cannot be undone.",
            confirmLabel: "Delete"
        ) {
            haptics.perform(.thud, enabled: settingsStore.displaySetting.enableUIHaptics)
            onClose()
            onDelete(assistant)
        }
        .sheet(isPresented: Binding(
            get: { zoomImage != nil },
            set: { if !$0 { zoomImage = nil } }
        )) {
            if let path = zoomImage {
                ZStack(alignment: .topLeading) {
                    Color.black.ignoresSafeArea()
                    DomChatLocalImageView(pathOrURL: path, maxPixelDimension: 1800, contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Button("Close") { zoomImage = nil }
                        .foregroundStyle(.white)
                        .padding(18)
                }
            }
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch activeTab {
        case .notes:
            detailCard(title: "Creator Notes", body: assistant.creatorNotes?.isEmpty == false ? assistant.creatorNotes! : "No creator notes provided.")
        case .personality:
            // Strictly `assistant.systemPrompt` only (Spec §6.2)
            detailCard(title: "Character Definition & System Prompt", body: assistant.systemPrompt.isEmpty ? "No system prompt defined." : assistant.systemPrompt)
        case .greetings:
            VStack(spacing: 10) {
                detailCard(title: "Greeting #1 (Default)", body: assistant.firstMessage.isEmpty ? "No default greeting set." : assistant.firstMessage)
                ForEach(Array(assistant.alternateGreetings.enumerated()), id: \.offset) { idx, g in
                    detailCard(title: "Alternate Greeting #\(idx + 2)", body: g)
                }
            }
        case .lorebooks:
            let linked = settingsStore.lorebooks.filter { assistant.enabledLorebookIds.contains($0.id) }
            VStack(spacing: 8) {
                ForEach(linked) { lb in
                    detailCard(title: lb.name, body: "\(lb.entries.count) entries · \(lb.description)")
                }
            }
        }
    }

    private func detailCard(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white.opacity(0.60))
            Text(body)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.92))
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        .padding(14)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
    }

    private func pillBadge(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white.opacity(0.75))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.08), in: Capsule())
    }

    private func tokenStatBox(_ label: String, _ val: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
            Text(val)
                .font(.subheadline.monospacedDigit().weight(.bold))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
    }

    private func secondaryBtn(_ title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.caption)
                Text(title).font(.caption.weight(.semibold))
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity).frame(height: 40)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(tint.opacity(0.28), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }

    private func triggerStartChatSequence() {
        guard startStage == 0 else { return }
        // Match Android v1.1.1 cadence: Pop on tap -> 520ms prepare -> 620ms emerald bloom -> Success -> 220ms -> enter chat
        haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
        withAnimation(.easeInOut(duration: 0.18)) { startStage = 1 }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(520))
            withAnimation(.easeOut(duration: 0.62)) {
                startStage = 2
                wipeProgress = 1.0
            }
            try? await Task.sleep(for: .milliseconds(620))
            // Fires at the END of the Start Chat button animation BEFORE entering chat
            haptics.perform(.success, enabled: settingsStore.displaySetting.enableUIHaptics)
            try? await Task.sleep(for: .milliseconds(220))
            onClose()
            onStartChat(assistant)
        }
    }
}
