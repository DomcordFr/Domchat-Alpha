import SwiftUI
import DomChatContracts
import DomChatDesignSystem

public struct DisplaySettingsView: View {
    private let settingsStore: any SettingsStoring
    private let haptics: any HapticPerforming

    public init(settingsStore: any SettingsStoring, haptics: any HapticPerforming) {
        self.settingsStore = settingsStore
        self.haptics = haptics
    }

    private var display: DisplaySetting { settingsStore.displaySetting }
    private var palette: DomChatThemePalette {
        DomChatThemePalette.resolve(
            id: display.themeId,
            dark: display.colorScheme != .light,
            isOled: display.uiSurfaceTier == .oled
        )
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                // Live Rounded Chat & Bubble Preview with Top/Bottom Edge Dissolves
                previewCard

                // Surface Tiers
                VStack(alignment: .leading, spacing: 12) {
                    Text("Interface Surface Style")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.onSurface)

                    Picker("UI Surface", selection: Binding(
                        get: { display.uiSurfaceTier },
                        set: { tier in
                            haptics.perform(.pop, enabled: display.enableUIHaptics)
                            settingsStore.updateDisplaySetting { d in
                                d.uiSurfaceTier = tier
                                if d.linkUiAndBubbleStyle {
                                    d.bubbleSurfaceTier = tier
                                }
                            }
                        }
                    )) {
                        ForEach(SurfaceTier.allCases) { tier in
                            Text(tier.displayName).tag(tier)
                        }
                    }
                    .pickerStyle(.segmented)

                    Toggle("Link UI & Chat Bubble Style", isOn: Binding(
                        get: { display.linkUiAndBubbleStyle },
                        set: { linked in
                            settingsStore.updateDisplaySetting { d in
                                d.linkUiAndBubbleStyle = linked
                                if linked { d.bubbleSurfaceTier = d.uiSurfaceTier }
                            }
                        }
                    ))
                    .foregroundStyle(palette.onSurface)

                    if !display.linkUiAndBubbleStyle {
                        Text("Chat Bubble Style")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.onSurface)
                        Picker("Bubble Style", selection: Binding(
                            get: { display.bubbleSurfaceTier },
                            set: { tier in
                                haptics.perform(.pop, enabled: display.enableUIHaptics)
                                settingsStore.updateDisplaySetting { $0.bubbleSurfaceTier = tier }
                            }
                        )) {
                            ForEach(SurfaceTier.allCases) { tier in
                                Text(tier.displayName).tag(tier)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                .padding(16)
                .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 20), display: display)

                // Theme Palettes
                VStack(alignment: .leading, spacing: 12) {
                    Text("Color Theme")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.onSurface)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                        ForEach(ThemePaletteID.allCases) { theme in
                            let itemPalette = DomChatThemePalette.resolve(id: theme, dark: true, isOled: false)
                            let selected = display.themeId == theme
                            Button {
                                haptics.perform(.pop, enabled: display.enableUIHaptics)
                                settingsStore.updateDisplaySetting { $0.themeId = theme }
                            } label: {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(itemPalette.primary)
                                        .frame(width: 16, height: 16)
                                    Text(theme.displayName)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(palette.onSurface)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(itemPalette.surfaceContainer)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .strokeBorder(selected ? palette.primary : DomChatTokens.specularBorderSubtle, lineWidth: selected ? 1.5 : 0.5)
                                        )
                                )
                            }
                        }
                    }
                }
                .padding(16)
                .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 20), display: display)

                // Optics & Typography Sliders (Living Liquid Slider)
                VStack(alignment: .leading, spacing: 16) {
                    sliderRow(
                        title: "UI Surface Opacity",
                        value: Binding(
                            get: { display.glassAlpha },
                            set: { v in settingsStore.updateDisplaySetting { $0.glassAlpha = v } }
                        ),
                        range: 0...1,
                        formatter: { String(format: "%.0f%%", $0 * 100) }
                    )

                    sliderRow(
                        title: "Chat Bubble Opacity",
                        value: Binding(
                            get: { display.chatBubbleAlpha },
                            set: { v in settingsStore.updateDisplaySetting { $0.chatBubbleAlpha = v } }
                        ),
                        range: 0...1,
                        formatter: { String(format: "%.0f%%", $0 * 100) }
                    )

                    sliderRow(
                        title: "Message Font Scale",
                        value: Binding(
                            get: { display.fontSizeRatio },
                            set: { v in settingsStore.updateDisplaySetting { $0.fontSizeRatio = v } }
                        ),
                        range: 0.75...1.45,
                        step: 0.05,
                        formatter: { String(format: "%.2fx", $0) }
                    )

                    Toggle("Interactive Glass Physics", isOn: Binding(
                        get: { display.interactiveGlassPhysics },
                        set: { v in settingsStore.updateDisplaySetting { $0.interactiveGlassPhysics = v } }
                    ))
                    .foregroundStyle(palette.onSurface)

                    Toggle("Haptic Feedback", isOn: Binding(
                        get: { display.enableUIHaptics },
                        set: { v in settingsStore.updateDisplaySetting { $0.enableUIHaptics = v } }
                    ))
                    .foregroundStyle(palette.onSurface)
                }
                .padding(16)
                .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 20), display: display)
            }
            .padding(16)
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("Appearance & Liquid Glass")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Live Preview")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.onSurfaceVariant)

            VStack(spacing: 10) {
                HStack {
                    Text("\"Notice how the edges dissolve cleanly.\"")
                        .font(.caption)
                        .foregroundStyle(palette.onSurface)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .adaptiveGlassSurface(
                            in: RoundedRectangle(cornerRadius: 16),
                            kind: .chatBubble,
                            display: display
                        )
                    Spacer()
                }
                HStack {
                    Spacer()
                    Text("Looks super sharp on \(display.resolvedBubbleTier.displayName)!")
                        .font(.caption)
                        .foregroundStyle(palette.onSurface)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .adaptiveGlassSurface(
                            in: RoundedRectangle(cornerRadius: 16),
                            kind: .chatBubble,
                            display: display
                        )
                }
            }
            .padding(12)
            .background(
                LinearGradient(
                    colors: [palette.primary.opacity(0.28), palette.surfaceContainer, Color.black],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
        }
        .padding(14)
        .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 20), display: display)
    }

    private func sliderRow(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double? = nil,
        formatter: @escaping (Double) -> String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(palette.onSurface)
                Spacer()
                Text(formatter(value.wrappedValue))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(palette.onSurfaceVariant)
            }
            DomChatSlider(
                value: value,
                in: range,
                step: step,
                accent: palette.primary,
                display: display,
                valueFormatter: formatter
            )
        }
    }
}
