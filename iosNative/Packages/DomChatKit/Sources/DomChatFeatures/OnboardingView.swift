import SwiftUI
import DomChatContracts
import DomChatDesignSystem

private enum OnboardingStep: Int, CaseIterable {
    case intro = 0
    case providerOverview = 1
    case guidedKey = 2
    case manualDefaults = 3
    case success = 4
}

/// Complete Android Onboarding Flow (Spec §8.11):
/// `Intro` (124pt `DomChatSetupIcon` drop + concentric ripple + `Thud`) ->
/// `ProviderOverview` (Pinned NanoGPT + OpenRouter + Ollama) ->
/// `GuidedKey` (API Key entry in Keychain) ->
/// `ManualDefaults` (Chat / Title / Summarizer / OCR cards) ->
/// `Success` (`Start chatting`).
public struct OnboardingView: View {
    private let settingsStore: any SettingsStoring
    private let keychain: any KeychainStoring
    private let haptics: any HapticPerforming
    private let onComplete: () -> Void

    @State private var step: OnboardingStep = .intro
    @State private var dropFinished = false
    @State private var rippleScale: CGFloat = 0.65
    @State private var selectedPreset: CatalogProviderPreset = DomChatCatalog.nanoGPTPreset
    @State private var apiKeyInput: String = ""

    public init(
        settingsStore: any SettingsStoring,
        keychain: any KeychainStoring,
        haptics: any HapticPerforming,
        onComplete: @escaping () -> Void
    ) {
        self.settingsStore = settingsStore
        self.keychain = keychain
        self.haptics = haptics
        self.onComplete = onComplete
    }

    private var recommendedPresets: [CatalogProviderPreset] {
        var list = [DomChatCatalog.nanoGPTPreset]
        list.append(contentsOf: DomChatCatalog.shared.catalogProviders.filter(\.setupRecommended).prefix(4))
        return list
    }

    public var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                switch step {
                case .intro:
                    introStage
                case .providerOverview:
                    providerOverviewStage
                case .guidedKey:
                    guidedKeyStage
                case .manualDefaults:
                    manualDefaultsStage
                case .success:
                    successStage
                }

                Spacer()

                bottomNavButtons
                    .padding(.bottom, 30)
            }
            .padding(.horizontal, 24)
        }
        .domChatKeyboardDoneToolbar()
        .onAppear {
            if step == .intro && !dropFinished {
                withAnimation(.easeInOut(duration: 0.72)) {
                    dropFinished = true
                }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(720))
                    haptics.perform(.thud, enabled: settingsStore.displaySetting.enableUIHaptics)
                    withAnimation(.easeOut(duration: 1.1).repeatForever(autoreverses: false)) {
                        rippleScale = 1.65
                    }
                }
            }
        }
    }

    private var introStage: some View {
        VStack(spacing: 22) {
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .stroke(Color.white.opacity(dropFinished ? 0.14 : 0.0), lineWidth: 1)
                        .frame(width: CGFloat(72 + i * 18) * rippleScale, height: CGFloat(72 + i * 18) * rippleScale)
                }

                Image("DomChatSetupIcon", bundle: .main)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 124, height: 124)
                    .offset(y: dropFinished ? 0 : -140)
                    .scaleEffect(dropFinished ? 1.0 : 0.85)
            }
            .frame(height: 170)

            Text("Let's get you set up on Domchat!")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)

            Text("Roleplay-first client with SillyTavern presets, Lorebooks, NanoGPT & OpenRouter support, and pure OLED glass.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.65))
                .multilineTextAlignment(.center)
        }
    }

    private var providerOverviewStage: some View {
        VStack(spacing: 16) {
            Text("Pick an AI Provider")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(.white)
            Text("Start with one of the recommended presets or add your own custom endpoint anytime.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.60))
                .multilineTextAlignment(.center)

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(recommendedPresets) { preset in
                        let selected = selectedPreset.id == preset.id
                        Button {
                            selectedPreset = preset
                        } label: {
                            HStack(spacing: 12) {
                                DomChatSvgIconView(
                                    slug: preset.isPinnedNanoGPT ? "nanogpt" : (preset.iconSlug ?? preset.type),
                                    size: 26,
                                    color: .white
                                )
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.name).font(.subheadline.weight(.bold)).foregroundStyle(.white)
                                    Text(preset.setupDescription ?? preset.description)
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.62))
                                        .lineLimit(2)
                                }
                                Spacer()
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected ? .white : .white.opacity(0.3))
                            }
                            .padding(14)
                            .background(Color.black, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(selected ? DomChatTokens.specularBorderGradient : DomChatTokens.specularBorderSubtle, lineWidth: selected ? 1.0 : 0.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 340)
        }
    }

    private var guidedKeyStage: some View {
        VStack(spacing: 16) {
            DomChatSvgIconView(
                slug: selectedPreset.isPinnedNanoGPT ? "nanogpt" : (selectedPreset.iconSlug ?? selectedPreset.type),
                size: 46,
                color: .white
            )
            Text("Connect \(selectedPreset.name)")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(.white)

            SecureField("Paste API Key (saved in iOS Keychain)", text: $apiKeyInput)
                .padding(14)
                .foregroundStyle(.white)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))

            if let urlStr = selectedPreset.apiKeyURL, let url = URL(string: urlStr) {
                Link("Get your \(selectedPreset.name) API key", destination: url)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(rgbHex: 0x93C5FD))
            }
        }
    }

    private var manualDefaultsStage: some View {
        let previewName = selectedPreset.setupModels.first ?? settingsStore.activeModel()?.model.displayName ?? "Auto-selected"
        return VStack(spacing: 14) {
            Text("Default Model Roles")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(.white)
            DomChatSettingsGroup(cornerRadius: 16) {
                DomChatSettingItem(icon: "bubble.left", iconColor: .white, title: "Chat Model", subtitle: previewName, showDivider: false)
                DomChatSettingItem(icon: "text.badge.star", iconColor: .white, title: "Title Generation", subtitle: "Uses Chat Model if unset", showDivider: false)
                DomChatSettingItem(icon: "text.justify.left", iconColor: .white, title: "Summarizer Model", subtitle: "For context compaction", showDivider: false)
                DomChatSettingItem(icon: "doc.text.viewfinder", iconColor: .white, title: "OCR Model", subtitle: "For reading screenshots", showDivider: false)
            }
            Text("You can customize each role individually later in Settings → Default Models.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.55))
                .multilineTextAlignment(.center)
        }
    }

    private var successStage: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(Color.black)
                    .frame(width: 78, height: 78)
                    .overlay(Circle().strokeBorder(DomChatTokens.specularBorderGradient, lineWidth: 1.0))
                AnimatedCheckmarkPath(color: .white, lineWidth: 3.0, duration: 0.55)
                    .frame(width: 34, height: 34)
            }
            Text("You're All Set!")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(.white)
            Text("Your API key is encrypted in iOS Keychain. You can import Android backups, SillyTavern presets, or PNG cards anytime in Settings.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.65))
                .multilineTextAlignment(.center)
        }
    }

    private var bottomNavButtons: some View {
        HStack(spacing: 12) {
            if step == .intro {
                Button("Skip intro") {
                    DomChatKeyboard.dismiss()
                    commitSelectedProvider()
                    settingsStore.hasCompletedOnboarding = true
                    onComplete()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 108, height: 52)
                .background(Color.white.opacity(0.08), in: Capsule())
                .buttonStyle(.plain)
            } else if step != .success {
                Button {
                    DomChatKeyboard.dismiss()
                    if let prev = OnboardingStep(rawValue: step.rawValue - 1) {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) { step = prev }
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 52, height: 52)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
            }

            if step == .providerOverview || step == .guidedKey {
                Button("Skip") {
                    DomChatKeyboard.dismiss()
                    commitSelectedProvider()
                    settingsStore.hasCompletedOnboarding = true
                    onComplete()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 78, height: 52)
                .background(Color.white.opacity(0.08), in: Capsule())
                .buttonStyle(.plain)
            }

            Button {
                DomChatKeyboard.dismiss()
                haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                switch step {
                case .intro:
                    withAnimation { step = .providerOverview }
                case .providerOverview:
                    withAnimation { step = .guidedKey }
                case .guidedKey:
                    commitSelectedProvider()
                    withAnimation { step = .manualDefaults }
                case .manualDefaults:
                    withAnimation { step = .success }
                case .success:
                    haptics.perform(.success, enabled: settingsStore.displaySetting.enableUIHaptics)
                    commitSelectedProvider()
                    settingsStore.hasCompletedOnboarding = true
                    onComplete()
                }
            } label: {
                Text(step == .success ? "Start chatting" : "Continue")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .background(Color.white, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private func commitSelectedProvider() {
        let cleanKey = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let isLocal = selectedPreset.baseURL.contains("localhost") || selectedPreset.baseURL.contains("127.0.0.1")
        guard !cleanKey.isEmpty || isLocal else { return }
        let existingIdx = settingsStore.providers.firstIndex {
            $0.name.caseInsensitiveCompare(selectedPreset.name) == .orderedSame
        }
        let targetProvider: AIProviderConfig
        if let existingIdx {
            targetProvider = settingsStore.providers[existingIdx]
        } else {
            let existingIds = Set(settingsStore.providers.map(\.id))
            let created = selectedPreset.toProviderConfig(existingIds: existingIds)
            settingsStore.providers.insert(created, at: 0)
            targetProvider = created
        }
        if !cleanKey.isEmpty {
            try? keychain.saveSecret(cleanKey, forKey: "provider.\(targetProvider.id.uuidString)")
        }
        if let m = targetProvider.models.first {
            settingsStore.selectedChatModelId = m.id
        }
    }
}
