import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import CoreText
import UserNotifications
import DomChatContracts
import DomChatDesignSystem

// MARK: - 1. Display & Theme Settings (`SettingDisplayPage`, Spec §8.2)

public struct DisplaySettingsView: View {
    private let settingsStore: any SettingsStoring
    private let haptics: any HapticPerforming

    @State private var openSubPage: DisplaySubRoute? = nil

    private enum DisplaySubRoute: Hashable, Identifiable {
        case surfaceOptics
        case chatBubbles
        case wallpaper
        case fonts
        var id: Self { self }
    }

    public init(settingsStore: any SettingsStoring, haptics: any HapticPerforming) {
        self.settingsStore = settingsStore
        self.haptics = haptics
    }

    private var display: DisplaySetting { settingsStore.displaySetting }

    public var body: some View {
        DomChatOneUIScaffold(title: "Display & Theme", bottomChinHeight: 72) {
            VStack(spacing: 16) {
                // Interactive 232pt RootLiveThemeStage (`Seraphina`)
                ZStack {
                    Color.black
                    if let wp = display.globalBackgroundPath {
                        DomChatLocalImageView(pathOrURL: wp, maxPixelDimension: 720, contentMode: .fill)
                            .blur(radius: display.globalBackgroundBlur * 0.25)
                    }
                    Color.black.opacity(max(0.25, display.globalBackgroundDim))

                    VStack(spacing: 10) {
                        // Tapping Top Bar -> Surface Optics
                        HStack {
                            Image(systemName: "line.3.horizontal").font(.caption)
                            Spacer()
                            Text("Seraphina").font(.caption.weight(.bold))
                            Spacer()
                            Circle().stroke(Color.white.opacity(0.6), lineWidth: 2).frame(width: 12, height: 12)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.75), in: Capsule())
                        .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                        .onTapGesture { openSubPage = .surfaceOptics }

                        Spacer(minLength: 4)

                        // Tapping Bubbles -> Chat Bubbles
                        VStack(spacing: 6) {
                            HStack {
                                Text("*The candlelight flickers across the obsidian table.*")
                                    .font(.caption)
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 16))
                                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                                Spacer()
                            }
                            HStack {
                                Spacer()
                                Text("\"Ready whenever you are.\"")
                                    .font(.caption)
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
                                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                            }
                        }
                        .onTapGesture { openSubPage = .chatBubbles }

                        Spacer(minLength: 4)

                        Text("Tap top bar, bubbles, or backdrop to edit")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.48))
                    }
                    .padding(14)
                }
                .frame(height: 232)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                .contentShape(Rectangle())
                .onTapGesture { openSubPage = .wallpaper }

                // Link UI & Bubbles Card
                DomChatSettingsGroup {
                    DomChatSettingItem(
                        icon: "link",
                        iconColor: .white,
                        title: "Link UI & Bubbles",
                        subtitle: "Share glass optics across chrome and chat bubbles",
                        showDivider: false
                    ) {
                        DomChatGlassSwitch(isOn: Binding(
                            get: { display.linkUiAndBubbleStyle },
                            set: { linked in
                                settingsStore.updateDisplaySetting { d in
                                    d.linkUiAndBubbleStyle = linked
                                    if linked { d.bubbleSurfaceTier = d.uiSurfaceTier }
                                }
                            }
                        ))
                    }
                }

                // Appearance & Behavior Navigation Group
                DomChatSettingsGroup(title: "Appearance & Behavior", cornerRadius: 16) {
                    DomChatSettingItem(
                        icon: "drop.halffull",
                        iconColor: .white,
                        title: "Surface & Bar Optics",
                        subtitle: "\(display.uiSurfaceTier.displayName) · Alpha \(Int(display.glassAlpha * 100))%",
                        showDivider: false,
                        action: { openSubPage = .surfaceOptics }
                    ) { chevron }

                    DomChatSettingItem(
                        icon: "bubble.left.and.bubble.right.fill",
                        iconColor: .white,
                        title: "Chat Bubbles",
                        subtitle: display.chatMessageStyle.displayName,
                        showDivider: false,
                        action: { openSubPage = .chatBubbles }
                    ) { chevron }

                    DomChatSettingItem(
                        icon: "photo.artframe",
                        iconColor: .white,
                        title: "Wallpaper & Atmosphere",
                        subtitle: display.globalBackgroundPath == nil ? "None configured" : "Custom Image Active",
                        showDivider: false,
                        action: { openSubPage = .wallpaper }
                    ) { chevron }

                    DomChatSettingItem(
                        icon: "textformat.size",
                        iconColor: .white,
                        title: "Fonts & Typography",
                        subtitle: display.useSystemFont ? "System Font" : (display.customFontName ?? "Custom Font"),
                        showDivider: false,
                        action: { openSubPage = .fonts }
                    ) { chevron }
                }
            }
            .padding(.horizontal, 16)
        }
        .navigationDestination(item: $openSubPage) { route in
            switch route {
            case .surfaceOptics:
                SurfaceOpticsSubPage(settingsStore: settingsStore, haptics: haptics)
            case .chatBubbles:
                ChatBubblesSubPage(settingsStore: settingsStore, haptics: haptics)
            case .wallpaper:
                WallpaperSubPage(settingsStore: settingsStore)
            case .fonts:
                FontsAndTypographyView(settingsStore: settingsStore, haptics: haptics)
            }
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.45))
    }
}

// MARK: - Surface & Bar Optics SubPage (`MaterialModeDeck`)

private struct SurfaceOpticsSubPage: View {
    let settingsStore: any SettingsStoring
    let haptics: any HapticPerforming
    @State private var showGlassTintPicker = false

    private var display: DisplaySetting { settingsStore.displaySetting }

    var body: some View {
        DomChatOneUIScaffold(title: "Surface & Bar Optics") {
            VStack(spacing: 16) {
                DomChatSegmentedTabs(
                    tabs: SurfaceTier.allCases,
                    selection: Binding(
                        get: { display.uiSurfaceTier },
                        set: { tier in
                            haptics.perform(.pop, enabled: display.enableUIHaptics)
                            settingsStore.updateDisplaySetting { d in
                                d.uiSurfaceTier = tier
                                if d.linkUiAndBubbleStyle { d.bubbleSurfaceTier = tier }
                            }
                            DomChatToastCenter.shared.show("Applied \(tier.displayName) surface", style: .restart)
                        }
                    ),
                    label: { $0.displayName }
                )

                if display.uiSurfaceTier == .oled {
                    DomChatSettingsGroup {
                        DomChatSettingItem(
                            icon: "moon.stars.fill",
                            iconColor: .white,
                            title: "Pure OLED Active",
                            subtitle: "True #000000 black surfaces with crisp 0.5pt hairline specular borders for peak contrast & 120fps speed.",
                            showDivider: false
                        )
                    }
                } else {
                    DomChatSettingsGroup(title: "Glass Tunables") {
                        VStack(spacing: 12) {
                            DomChatSlider(
                                value: Binding(get: { display.glassAlpha }, set: { v in settingsStore.updateDisplaySetting { $0.glassAlpha = v } }),
                                in: 0...1,
                                step: 0.05,
                                label: "UI Glass Opacity",
                                display: display
                            )
                            DomChatSlider(
                                value: Binding(get: { display.glassBlur }, set: { v in settingsStore.updateDisplaySetting { $0.glassBlur = v } }),
                                in: 0...100,
                                step: 2,
                                label: "UI Glass Blur Radius",
                                display: display,
                                valueFormatter: { "\(Int($0)) pt" }
                            )
                            if display.uiSurfaceTier == .liquidGlass || display.uiSurfaceTier == .fullWaterLens {
                                DomChatSlider(
                                    value: Binding(get: { display.glassDepthScale }, set: { v in settingsStore.updateDisplaySetting { $0.glassDepthScale = v } }),
                                    in: 0...3.0,
                                    step: 0.1,
                                    label: "Glass Depth / Refraction",
                                    display: display,
                                    valueFormatter: { String(format: "%.1fx", $0) }
                                )
                                DomChatSlider(
                                    value: Binding(get: { display.glassSpecularIntensity }, set: { v in settingsStore.updateDisplaySetting { $0.glassSpecularIntensity = v } }),
                                    in: 0...1,
                                    step: 0.05,
                                    label: "Specular Highlight",
                                    display: display
                                )
                            }
                            DomChatSettingItem(
                                icon: "eyedropper.halffull",
                                title: "Glass Tint Color",
                                subtitle: String(format: "#%08llX", display.glassTintHex),
                                showDivider: false,
                                action: { showGlassTintPicker = true }
                            ) {
                                Circle()
                                    .fill(Color(argbHex: display.glassTintHex))
                                    .frame(width: 24, height: 24)
                                    .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8))
                            }
                        }
                        .padding(14)
                    }
                }

                DomChatSettingsGroup(title: "Top & Bottom Fade Bars") {
                    VStack(spacing: 12) {
                        DomChatSlider(
                            value: Binding(get: { display.barGradientDensity }, set: { v in settingsStore.updateDisplaySetting { $0.barGradientDensity = v } }),
                            in: 0...1,
                            step: 0.05,
                            label: "Bar Gradient Density",
                            display: display
                        )
                        DomChatSlider(
                            value: Binding(get: { display.barGradientBlur }, set: { v in settingsStore.updateDisplaySetting { $0.barGradientBlur = v } }),
                            in: 0...60,
                            step: 2,
                            label: "Bar Gradient Blur",
                            display: display,
                            valueFormatter: { "\(Int($0)) pt" }
                        )
                    }
                    .padding(14)

                    if display.uiSurfaceTier == .liquidGlass || display.uiSurfaceTier == .fullWaterLens {
                        DomChatSettingItem(title: "Chromatic Dispersion", showDivider: false) {
                            DomChatGlassSwitch(isOn: Binding(
                                get: { display.glassChromaticDispersion },
                                set: { v in settingsStore.updateDisplaySetting { $0.glassChromaticDispersion = v } }
                            ))
                        }
                    }
                }

                DomChatSettingsGroup(title: "Theme Accent & Motion") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Palette")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.65))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                            ForEach(ThemePaletteID.allCases) { theme in
                                let itemPalette = DomChatThemePalette.resolve(id: theme, dark: true, isOled: false)
                                let selected = display.themeId == theme
                                Button {
                                    settingsStore.updateDisplaySetting { $0.themeId = theme }
                                } label: {
                                    HStack(spacing: 8) {
                                        Circle().fill(itemPalette.primary).frame(width: 14, height: 14)
                                        Text(theme.displayName).font(.caption).foregroundStyle(.white).lineLimit(1)
                                        Spacer()
                                    }
                                    .padding(10)
                                    .background(Color.black, in: RoundedRectangle(cornerRadius: 12))
                                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? itemPalette.primary : Color.white.opacity(0.16), lineWidth: selected ? 1.2 : 0.5))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(14)

                    DomChatSettingItem(title: "New Chat on Start") {
                        DomChatGlassSwitch(isOn: Binding(
                            get: { settingsStore.createNewConversationOnStart },
                            set: { settingsStore.createNewConversationOnStart = $0 }
                        ))
                    }
                    DomChatSettingItem(title: "Notification on Completion") {
                        DomChatGlassSwitch(isOn: Binding(
                            get: { display.enableNotificationOnCompletion },
                            set: { v in
                                if v {
                                    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                                        Task { @MainActor in
                                            settingsStore.updateDisplaySetting { $0.enableNotificationOnCompletion = granted }
                                            if !granted {
                                                DomChatToastCenter.shared.show("Enable notifications in iOS Settings", style: .info)
                                            }
                                        }
                                    }
                                } else {
                                    settingsStore.updateDisplaySetting { $0.enableNotificationOnCompletion = false }
                                }
                            }
                        ))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Animation Speed")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.72))
                        HStack(spacing: 8) {
                            ForEach([("Fast", 0.5), ("Normal", 1.0), ("Lush", 1.5)], id: \.0) { label, mult in
                                let active = abs(display.animationSpeedMultiplier - mult) < 0.08
                                Button(label) {
                                    settingsStore.updateDisplaySetting { $0.animationSpeedMultiplier = mult }
                                }
                                .font(.caption.weight(active ? .bold : .medium))
                                .foregroundStyle(.white.opacity(active ? 1.0 : 0.68))
                                .frame(maxWidth: .infinity).frame(height: 34)
                                .background(Color.black, in: Capsule())
                                .overlay(
                                    Capsule().strokeBorder(
                                        active ? AnyShapeStyle(Color.white.opacity(0.75)) : AnyShapeStyle(DomChatTokens.specularBorderSubtle),
                                        lineWidth: active ? 0.9 : 0.5
                                    )
                                )
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    DomChatSettingItem(title: "Chat Switching Animation", showDivider: false) {
                        DomChatGlassSwitch(isOn: Binding(
                            get: { display.enableChatSwitchingAnimation },
                            set: { v in settingsStore.updateDisplaySetting { $0.enableChatSwitchingAnimation = v } }
                        ))
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .overlay {
            if showGlassTintPicker {
                DomChatColorPickerDialog(
                    title: "Glass Tint Color",
                    argbHex: Binding(
                        get: { display.glassTintHex },
                        set: { hex in settingsStore.updateDisplaySetting { $0.glassTintHex = hex } }
                    ),
                    onDismiss: { showGlassTintPicker = false }
                )
            }
        }
    }
}

// MARK: - Chat Bubbles SubPage

private struct ChatBubblesSubPage: View {
    let settingsStore: any SettingsStoring
    let haptics: any HapticPerforming
    @State private var showBubbleTintPicker = false

    private var display: DisplaySetting { settingsStore.displaySetting }

    var body: some View {
        DomChatOneUIScaffold(title: "Chat Bubbles") {
            VStack(spacing: 16) {
                DomChatSegmentedTabs(
                    tabs: ChatMessageStyle.allCases,
                    selection: Binding(
                        get: { display.chatMessageStyle },
                        set: { style in
                            haptics.perform(.pop, enabled: display.enableUIHaptics)
                            settingsStore.updateDisplaySetting { $0.chatMessageStyle = style }
                        }
                    ),
                    label: { $0.displayName }
                )

                if !display.linkUiAndBubbleStyle {
                    DomChatSettingsGroup(title: "Bubble Surface Material") {
                        DomChatSegmentedTabs(
                            tabs: SurfaceTier.allCases,
                            selection: Binding(
                                get: { display.bubbleSurfaceTier },
                                set: { tier in settingsStore.updateDisplaySetting { $0.bubbleSurfaceTier = tier } }
                            ),
                            label: { $0.displayName }
                        )
                        .padding(12)

                        if display.bubbleSurfaceTier == .oled {
                            DomChatSettingItem(
                                icon: "moon.stars.fill",
                                iconColor: .white,
                                title: "Pure OLED Bubbles Active",
                                subtitle: "Solid #000000 bubbles with hairline specular borders for peak contrast.",
                                showDivider: false
                            )
                        } else {
                            VStack(spacing: 12) {
                                DomChatSlider(
                                    value: Binding(get: { display.chatBubbleAlpha }, set: { v in settingsStore.updateDisplaySetting { $0.chatBubbleAlpha = v } }),
                                    in: 0...1,
                                    step: 0.05,
                                    label: "Bubble Opacity",
                                    display: display
                                )
                                DomChatSlider(
                                    value: Binding(get: { display.chatBubbleBlur }, set: { v in settingsStore.updateDisplaySetting { $0.chatBubbleBlur = v } }),
                                    in: 0...100,
                                    step: 2,
                                    label: "Bubble Blur Radius",
                                    display: display,
                                    valueFormatter: { "\(Int($0)) pt" }
                                )
                                DomChatSlider(
                                    value: Binding(get: { display.bubbleDepthScale }, set: { v in settingsStore.updateDisplaySetting { $0.bubbleDepthScale = v } }),
                                    in: 0...3.0,
                                    step: 0.1,
                                    label: "Bubble Depth / Refraction",
                                    display: display,
                                    valueFormatter: { String(format: "%.1fx", $0) }
                                )
                                DomChatSlider(
                                    value: Binding(get: { display.bubbleSpecularIntensity }, set: { v in settingsStore.updateDisplaySetting { $0.bubbleSpecularIntensity = v } }),
                                    in: 0...1,
                                    step: 0.05,
                                    label: "Bubble Specular Intensity",
                                    display: display
                                )
                                DomChatSettingItem(
                                    icon: "eyedropper.halffull",
                                    title: "Bubble Tint Color",
                                    subtitle: String(format: "#%08llX", display.chatBubbleTintHex),
                                    showDivider: false,
                                    action: { showBubbleTintPicker = true }
                                ) {
                                    Circle()
                                        .fill(Color(argbHex: display.chatBubbleTintHex))
                                        .frame(width: 24, height: 24)
                                        .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8))
                                }
                            }
                            .padding(14)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .overlay {
            if showBubbleTintPicker {
                DomChatColorPickerDialog(
                    title: "Bubble Tint Color",
                    argbHex: Binding(
                        get: { display.chatBubbleTintHex },
                        set: { hex in settingsStore.updateDisplaySetting { $0.chatBubbleTintHex = hex } }
                    ),
                    onDismiss: { showBubbleTintPicker = false }
                )
            }
        }
    }
}

// MARK: - Wallpaper & Atmosphere SubPage (188pt Seraphina Preview)

private struct WallpaperSubPage: View {
    let settingsStore: any SettingsStoring
    @State private var pickedItem: PhotosPickerItem? = nil
    @State private var showPicker = false

    private var display: DisplaySetting { settingsStore.displaySetting }

    var body: some View {
        DomChatOneUIScaffold(title: "Wallpaper & Atmosphere") {
            VStack(spacing: 16) {
                ZStack {
                    Color.black
                    if let path = display.globalBackgroundPath {
                        DomChatLocalImageView(pathOrURL: path, maxPixelDimension: 720, contentMode: .fill)
                            .blur(radius: display.globalBackgroundBlur * 0.35)
                    }
                    Color.black.opacity(display.globalBackgroundDim)
                    Text("Seraphina · Live Backdrop Preview")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .frame(height: 188)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))

                DomChatSettingsGroup(title: "Global Wallpaper") {
                    DomChatSettingItem(
                        icon: "photo.on.rectangle",
                        title: display.globalBackgroundPath == nil ? "Choose Wallpaper" : "Change Wallpaper",
                        subtitle: display.globalBackgroundPath == nil ? "Pick an image from Photos" : "Tap to replace current backdrop",
                        showDivider: display.globalBackgroundPath != nil,
                        action: { showPicker = true }
                    )
                    if display.globalBackgroundPath != nil {
                        DomChatSettingItem(
                            icon: "trash",
                            iconColor: .red,
                            title: "Remove Wallpaper",
                            showDivider: false,
                            action: { settingsStore.updateDisplaySetting { $0.globalBackgroundPath = nil } }
                        )
                    }
                }

                DomChatSettingsGroup(title: "Blur & Dimming") {
                    VStack(spacing: 12) {
                        DomChatSegmentedTabs(
                            tabs: BlurStylePreference.allCases,
                            selection: Binding(
                                get: { display.globalBackgroundBlurStyle },
                                set: { v in settingsStore.updateDisplaySetting { $0.globalBackgroundBlurStyle = v } }
                            ),
                            label: { $0.displayName }
                        )
                        DomChatSlider(
                            value: Binding(get: { display.globalBackgroundDim }, set: { v in settingsStore.updateDisplaySetting { $0.globalBackgroundDim = v } }),
                            in: 0...0.95,
                            step: 0.05,
                            label: "Wallpaper Dimming",
                            display: display
                        )
                        DomChatSlider(
                            value: Binding(get: { display.globalBackgroundBlur }, set: { v in settingsStore.updateDisplaySetting { $0.globalBackgroundBlur = v } }),
                            in: 0...100,
                            step: 2,
                            label: "Wallpaper Blur",
                            display: display,
                            valueFormatter: { "\(Int($0)) pt" }
                        )
                        if display.globalBackgroundBlurStyle == .bottomFade {
                            DomChatSlider(
                                value: Binding(get: { display.globalBackgroundBlurHeightFraction }, set: { v in settingsStore.updateDisplaySetting { $0.globalBackgroundBlurHeightFraction = v } }),
                                in: 0.1...1.0,
                                step: 0.05,
                                label: "Fade Blur Height",
                                display: display
                            )
                        }
                    }
                    .padding(14)
                }
            }
            .padding(.horizontal, 16)
        }
        .photosPicker(isPresented: $showPicker, selection: $pickedItem, matching: .images)
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let saved = settingsStore.saveLocalAssetImage(data: data, folder: "wallpapers", fileExtension: "jpg") {
                    settingsStore.updateDisplaySetting { $0.globalBackgroundPath = saved }
                }
                pickedItem = nil
            }
        }
    }
}

// MARK: - 2. Fonts & Typography View (`SettingFontsPage`, Spec §8.3)

public struct FontsAndTypographyView: View {
    private let settingsStore: any SettingsStoring
    private let haptics: any HapticPerforming

    @State private var previewMode = "App"
    @State private var fontCategory: FontCategory = .all
    @State private var showFontImporter = false
    @State private var fontError: String? = nil

    private enum FontCategory: String, CaseIterable, Identifiable {
        case all = "All"
        case sans = "Sans"
        case serif = "Serif"
        var id: String { rawValue }
    }

    private struct BundledFontSpec: Identifiable {
        let label: String
        let psName: String
        let category: FontCategory
        var id: String { psName }
    }

    private let bundledFonts: [BundledFontSpec] = [
        BundledFontSpec(label: "Geist Serif", psName: "GeistSerif-Heart", category: .serif),
        BundledFontSpec(label: "SF Pro", psName: "SFPro-Regular", category: .sans),
        BundledFontSpec(label: "Geist", psName: "Geist-Regular", category: .sans),
        BundledFontSpec(label: "Google Sans", psName: "GoogleSansFlex-Regular", category: .sans),
        BundledFontSpec(label: "New York", psName: "NewYork-Regular", category: .serif),
        BundledFontSpec(label: "Instrument Serif", psName: "InstrumentSerif-Regular", category: .serif),
    ]

    private let monoFonts: [(label: String, psName: String)] = [
        ("Geist Mono", "GeistMono-Regular"),
        ("SF Mono", "SFMono-Regular"),
        ("Google Sans Code", "GoogleSansCode-Regular"),
    ]

    public init(settingsStore: any SettingsStoring, haptics: any HapticPerforming) {
        self.settingsStore = settingsStore
        self.haptics = haptics
    }

    private var display: DisplaySetting { settingsStore.displaySetting }

    private func fontGridCard(_ spec: BundledFontSpec) -> some View {
        let isSelected: Bool = (display.customFontName ?? "") == spec.psName && (spec.psName.isEmpty == display.useSystemFont)
        let sampleFont: Font = spec.psName.isEmpty ? Font.system(size: 26, weight: .semibold) : Font.custom(spec.psName, size: 26)
        let strokeStyle: AnyShapeStyle = isSelected
            ? AnyShapeStyle(Color(rgbHex: 0x34D399))
            : AnyShapeStyle(DomChatTokens.specularBorderSubtle)
        let strokeWidth: CGFloat = isSelected ? 1.2 : 0.5

        return Button {
            settingsStore.updateDisplaySetting { d in
                d.useSystemFont = spec.psName.isEmpty
                d.customFontName = spec.psName.isEmpty ? nil : spec.psName
            }
            haptics.perform(.tick, enabled: display.enableUIHaptics)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Aa")
                        .font(sampleFont)
                        .foregroundStyle(.white)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(rgbHex: 0x34D399))
                    }
                }
                Text(spec.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(strokeStyle, lineWidth: strokeWidth)
            )
        }
        .buttonStyle(.plain)
    }

    private var filteredFonts: [BundledFontSpec] {
        guard fontCategory != .all else { return bundledFonts }
        return bundledFonts.filter { $0.category == fontCategory }
    }

    public var body: some View {
        DomChatOneUIScaffold(
            title: "Fonts & Typography",
            bottomChinHeight: 52,
            trailing: {
                Button("Reset") {
                    settingsStore.updateDisplaySetting { d in
                        d.useSystemFont = true
                        d.customFontName = nil
                        d.codeFontName = "GeistMono-Regular"
                        d.fontSizeRatio = 1.0
                        d.typographyLineSpacing = 1.0
                        d.typographyLetterSpacing = 0.0
                    }
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    DomChatToastCenter.shared.show("Typography reset", style: .info)
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Color.white.opacity(0.10), in: Capsule())
                .buttonStyle(.plain)
            }
        ) {
            VStack(spacing: 16) {
                // Stacked Live AnimatedFontPreviewCard (Headline + Dialogue/Action + Monospace)
                DomChatSettingsGroup(cornerRadius: 16) {
                    let bodyFont: Font = display.useSystemFont || display.customFontName == nil
                        ? .system(size: 15 * display.fontSizeRatio)
                        : .custom(display.customFontName!, size: 15 * display.fontSizeRatio)
                    let titleFont: Font = display.useSystemFont || display.customFontName == nil
                        ? .system(size: 20 * display.fontSizeRatio, weight: .bold)
                        : .custom(display.customFontName!, size: 20 * display.fontSizeRatio)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Twilight Over Obsidian Harbor")
                            .font(titleFont)
                            .tracking(display.typographyLetterSpacing * 2.0)
                            .foregroundStyle(.white)
                        Text("*The lantern flickered across the rain-slicked cobblestones.* \"Ready whenever you are.\"")
                            .font(bodyFont)
                            .tracking(display.typographyLetterSpacing * 2.0)
                            .lineSpacing(max(0, (display.typographyLineSpacing - 0.85) * 14.0))
                            .foregroundStyle(.white.opacity(0.86))
                        Text("let roleplay = DomChat.render(markdown: \"**Hello**\")")
                            .font(.custom(display.codeFontName ?? "GeistMono-Regular", size: 12.5 * display.fontSizeRatio))
                            .foregroundStyle(Color(rgbHex: 0x7EC8E3))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .padding(16)
                }

                DomChatSettingsGroup(cornerRadius: 16) {
                    DomChatSettingItem(
                        icon: "textformat",
                        iconColor: .white,
                        title: "Use System Font",
                        subtitle: "Bypass custom app font families and use native San Francisco",
                        showDivider: false
                    ) {
                        DomChatGlassSwitch(isOn: Binding(
                            get: { display.useSystemFont },
                            set: { useSys in
                                settingsStore.updateDisplaySetting { d in
                                    d.useSystemFont = useSys
                                    if !useSys && (d.customFontName ?? "").isEmpty {
                                        d.customFontName = "Geist-Regular"
                                    }
                                }
                            }
                        ))
                    }
                }

                DomChatExpandableContent(visible: !display.useSystemFont) {
                    VStack(spacing: 16) {
                        DomChatSegmentedTabs(tabs: FontCategory.allCases, selection: $fontCategory, height: 36, label: \.rawValue)

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            ForEach(filteredFonts, id: \.psName) { (spec: BundledFontSpec) in
                                fontGridCard(spec)
                            }
                        }

                        DomChatSettingsGroup(title: "Custom Fonts", cornerRadius: 16) {
                            DomChatSettingItem(
                                icon: "plus.circle.fill",
                                iconColor: .white,
                                title: "Import Custom Font (.ttf / .otf)",
                                subtitle: fontError,
                                showDivider: false,
                                action: { showFontImporter = true }
                            )
                        }

                        DomChatSettingsGroup(title: "Typography Fine-Tuning", cornerRadius: 16) {
                            VStack(spacing: 12) {
                                DomChatSlider(
                                    value: Binding(get: { min(1.35, max(0.85, display.fontSizeRatio)) }, set: { v in settingsStore.updateDisplaySetting { $0.fontSizeRatio = min(1.35, max(0.85, v)) } }),
                                    in: 0.85...1.35,
                                    step: 0.05,
                                    label: "Font Size",
                                    stickyPoints: [1.0],
                                    display: display,
                                    valueFormatter: { String(format: "%.2fx", $0) }
                                )
                                DomChatSlider(
                                    value: Binding(get: { display.typographyLineSpacing }, set: { v in settingsStore.updateDisplaySetting { $0.typographyLineSpacing = v } }),
                                    in: 0.90...1.35,
                                    step: 0.05,
                                    label: "Line Spacing",
                                    stickyPoints: [1.0],
                                    display: display,
                                    valueFormatter: { String(format: "%.2fx", $0) }
                                )
                                DomChatSlider(
                                    value: Binding(get: { display.typographyLetterSpacing }, set: { v in settingsStore.updateDisplaySetting { $0.typographyLetterSpacing = v } }),
                                    in: -0.03...0.08,
                                    step: 0.01,
                                    label: "Letter Spacing",
                                    stickyPoints: [0.0],
                                    display: display,
                                    valueFormatter: { String(format: "%.2f", $0) }
                                )
                            }
                            .padding(14)
                        }
                    }
                }

                DomChatSettingsGroup(title: "Code / Monospace Font", cornerRadius: 16) {
                    ForEach(Array(monoFonts.enumerated()), id: \.element.psName) { idx, spec in
                        let selected = (display.codeFontName ?? "GeistMono-Regular") == spec.psName
                        DomChatSettingItem(
                            title: spec.label,
                            subtitle: "func sendMessage() { return true }",
                            showDivider: false,
                            action: {
                                settingsStore.updateDisplaySetting { $0.codeFontName = spec.psName }
                                haptics.perform(.tick, enabled: display.enableUIHaptics)
                            }
                        ) {
                            if selected {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.white)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .fileImporter(isPresented: $showFontImporter, allowedContentTypes: [.font, .data], allowsMultipleSelection: false) { result in
            fontError = nil
            do {
                guard let url = try result.get().first else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                if let savedPath = settingsStore.saveLocalAssetImage(data: data, folder: "custom_fonts", fileExtension: url.pathExtension) {
                    let savedURL = URL(fileURLWithPath: savedPath) as CFURL
                    CTFontManagerRegisterFontsForURL(savedURL, .process, nil)
                    if let provider = CGDataProvider(url: savedURL),
                       let cgFont = CGFont(provider),
                       let ps = cgFont.postScriptName as String? {
                        settingsStore.updateDisplaySetting {
                            $0.useSystemFont = false
                            $0.customFontName = ps
                        }
                        DomChatToastCenter.shared.show("Loaded font \(ps)", style: .success)
                    }
                }
            } catch {
                fontError = error.localizedDescription
            }
        }
    }
}
