import SwiftUI
import DomChatContracts
import DomChatDesignSystem

public struct OnboardingView: View {
    private let settingsStore: any SettingsStoring
    private let keychain: any KeychainStoring
    private let haptics: any HapticPerforming
    private let onComplete: () -> Void

    @State private var step: Int = 0
    @State private var apiKeyInput: String = ""
    @State private var selectedProviderIdx: Int = 0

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

    private var display: DisplaySetting { settingsStore.displaySetting }
    private var palette: DomChatThemePalette {
        DomChatThemePalette.resolve(id: display.themeId, dark: display.colorScheme != .light, isOled: display.uiSurfaceTier == .oled)
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()

                if step == 0 {
                    DomChatAvatarView(
                        source: .asset(name: "GenericalAvatar"),
                        fallbackName: "Generical",
                        size: 92,
                        tint: palette.primary
                    )
                    Text("Welcome to DomChat")
                        .font(.largeTitle.bold())
                    Text("Native iOS roleplay client with SillyTavern presets, Tavo regex packs, Lorebooks, PNG Character Cards, and iOS 26 Liquid Glass.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                } else if step == 1 {
                    Text("Choose Surface Style")
                        .font(.title2.bold())
                    Picker("Surface", selection: Binding(
                        get: { display.uiSurfaceTier },
                        set: { tier in
                            haptics.perform(.pop, enabled: display.enableUIHaptics)
                            settingsStore.updateDisplaySetting { d in
                                d.uiSurfaceTier = tier
                                d.bubbleSurfaceTier = tier
                            }
                        }
                    )) {
                        ForEach(SurfaceTier.allCases) { tier in
                            Text(tier.displayName).tag(tier)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 24)
                } else {
                    Text("Connect an AI Provider")
                        .font(.title2.bold())
                    if !settingsStore.providers.isEmpty {
                        Picker("Provider", selection: $selectedProviderIdx) {
                            ForEach(Array(settingsStore.providers.enumerated()), id: \.element.id) { idx, p in
                                Text(p.name).tag(idx)
                            }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, 24)

                        SecureField("Paste API Key (stored in iOS Keychain)", text: $apiKeyInput)
                            .padding(14)
                            .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 14), display: display)
                            .padding(.horizontal, 24)
                    }
                    Text("You can also skip and configure providers or import an Android backup later in Settings.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }

                Spacer()

                HStack(spacing: 12) {
                    if step > 0 {
                        Button("Back") {
                            withAnimation { step -= 1 }
                        }
                        .buttonStyle(.bordered)
                    }
                    Button(step < 2 ? "Continue" : "Start Chatting") {
                        haptics.perform(.pop, enabled: display.enableUIHaptics)
                        if step < 2 {
                            withAnimation { step += 1 }
                        } else {
                            let cleanKey = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !cleanKey.isEmpty, selectedProviderIdx < settingsStore.providers.count {
                                let pid = settingsStore.providers[selectedProviderIdx].id
                                try? keychain.saveSecret(cleanKey, forKey: "provider.\(pid.uuidString)")
                                if let firstModel = settingsStore.providers[selectedProviderIdx].models.first {
                                    settingsStore.selectedChatModelId = firstModel.id
                                }
                            }
                            settingsStore.hasCompletedOnboarding = true
                            onComplete()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.bottom, 32)
            }
            .background(palette.background.ignoresSafeArea())
        }
    }
}
