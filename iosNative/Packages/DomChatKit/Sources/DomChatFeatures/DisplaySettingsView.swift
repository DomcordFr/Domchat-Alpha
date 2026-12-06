import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import CoreText
import DomChatContracts
import DomChatDesignSystem

public struct DisplaySettingsView: View {
    private let settingsStore: any SettingsStoring
    private let haptics: any HapticPerforming

    @State private var selectedWallpaperItem: PhotosPickerItem? = nil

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
                previewCard

                // Color Scheme & Surface Tiers
                VStack(alignment: .leading, spacing: 12) {
                    Text("Color Scheme & Surface Style")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.onSurface)

                    Picker("Appearance", selection: Binding(
                        get: { display.colorScheme },
                        set: { scheme in
                            settingsStore.updateDisplaySetting { $0.colorScheme = scheme }
                        }
                    )) {
                        Text("System").tag(ColorSchemePreference.system)
                        Text("Dark").tag(ColorSchemePreference.dark)
                        Text("Light").tag(ColorSchemePreference.light)
                    }
                    .pickerStyle(.segmented)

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
                                        .overlay {
                                            if selected {
                                                RoundedRectangle(cornerRadius: 12)
                                                    .strokeBorder(palette.primary, lineWidth: 1.5)
                                            } else {
                                                RoundedRectangle(cornerRadius: 12)
                                                    .strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5)
                                            }
                                        }
                                )
                            }
                        }
                    }
                }
                .padding(16)
                .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 20), display: display)

                // Display Sub-Pages (Clean larger icons, no background/border boxes)
                VStack(spacing: 4) {
                    NavigationLink {
                        GlassOpticsSubPage(settingsStore: settingsStore, haptics: haptics)
                    } label: {
                        subPageRow(icon: "drop.halffull", title: "Liquid Glass Optics & Tint", subtitle: "Opacity, blur, specular & tint presets")
                    }
                    Divider().opacity(0.15)
                    NavigationLink {
                        TypographySubPage(settingsStore: settingsStore, haptics: haptics)
                    } label: {
                        subPageRow(icon: "textformat.size", title: "Typography, Fonts & RP Colors", subtitle: display.customFontName ?? "System Dynamic Type")
                    }
                    Divider().opacity(0.15)
                    NavigationLink {
                        WallpaperSubPage(settingsStore: settingsStore, selectedWallpaperItem: $selectedWallpaperItem)
                    } label: {
                        subPageRow(icon: "photo.on.rectangle.angled", title: "Chat Wallpaper & Backdrop", subtitle: display.globalBackgroundPath == nil ? "None" : "Custom Image")
                    }
                }
                .padding(14)
                .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 20), display: display)
            }
            .padding(16)
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("Appearance & Liquid Glass")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: selectedWallpaperItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let saved = settingsStore.saveLocalAssetImage(data: data, folder: "wallpapers", fileExtension: "jpg") {
                    settingsStore.updateDisplaySetting { $0.globalBackgroundPath = saved }
                }
                selectedWallpaperItem = nil
            }
        }
    }

    private func subPageRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(palette.primary)
                .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.onSurface)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(palette.onSurfaceVariant)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.onSurfaceVariant)
        }
        .padding(.vertical, 8)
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
                    Text("Looks sharp on \(display.resolvedBubbleTier.displayName)!")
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
}

// MARK: - Display Sub-Pages (Optics, Typography & Fonts, Wallpaper)

private struct GlassOpticsSubPage: View {
    let settingsStore: any SettingsStoring
    let haptics: any HapticPerforming

    private var display: DisplaySetting { settingsStore.displaySetting }
    private var palette: DomChatThemePalette {
        DomChatThemePalette.resolve(id: display.themeId, dark: display.colorScheme != .light, isOled: display.uiSurfaceTier == .oled)
    }

    private let tintOptions: [(name: String, hex: UInt64)] = [
        ("Clear", 0x00000000),
        ("Obsidian", 0x7E000000),
        ("Midnight", 0x60101826),
        ("Seafoam", 0x450E3A30),
        ("Rose", 0x453B1622),
    ]

    var body: some View {
        List {
            Section("Quick Glass Presets") {
                HStack(spacing: 8) {
                    presetBtn("Clear") { d in d.glassAlpha = 0.08; d.chatBubbleAlpha = 0.05; d.glassTintHex = 0; d.glassPresetName = "clear" }
                    presetBtn("Dark") { d in d.glassAlpha = 0.42; d.chatBubbleAlpha = 0.16; d.glassTintHex = 0x7E000000; d.glassPresetName = "dark" }
                    presetBtn("Frosted") { d in d.uiSurfaceTier = .frosted; d.glassAlpha = 0.55; d.glassPresetName = "frosted" }
                }
            }

            Section("Optics Sliders") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("UI Surface Opacity (\(Int(display.glassAlpha * 100))%)")
                    DomChatSlider(
                        value: Binding(get: { display.glassAlpha }, set: { v in settingsStore.updateDisplaySetting { $0.glassAlpha = v } }),
                        in: 0...1,
                        accent: palette.primary,
                        display: display
                    )
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Chat Bubble Opacity (\(Int(display.chatBubbleAlpha * 100))%)")
                    DomChatSlider(
                        value: Binding(get: { display.chatBubbleAlpha }, set: { v in settingsStore.updateDisplaySetting { $0.chatBubbleAlpha = v } }),
                        in: 0...1,
                        accent: palette.primary,
                        display: display
                    )
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Specular Rim Intensity (\(Int(display.glassSpecularIntensity * 100))%)")
                    DomChatSlider(
                        value: Binding(get: { display.glassSpecularIntensity }, set: { v in settingsStore.updateDisplaySetting { $0.glassSpecularIntensity = v } }),
                        in: 0...1,
                        accent: palette.primary,
                        display: display
                    )
                }
                Toggle("Interactive Glass Physics", isOn: Binding(
                    get: { display.interactiveGlassPhysics },
                    set: { v in settingsStore.updateDisplaySetting { $0.interactiveGlassPhysics = v } }
                ))
                Toggle("Haptic Feedback", isOn: Binding(
                    get: { display.enableUIHaptics },
                    set: { v in settingsStore.updateDisplaySetting { $0.enableUIHaptics = v } }
                ))
            }

            Section("Glass Tint") {
                ForEach(tintOptions, id: \.name) { opt in
                    Button {
                        haptics.perform(.tick, enabled: display.enableUIHaptics)
                        settingsStore.updateDisplaySetting { $0.glassTintHex = opt.hex }
                    } label: {
                        HStack {
                            Circle().fill(opt.hex == 0 ? Color.clear : Color(argbHex: opt.hex))
                                .frame(width: 20, height: 20)
                                .overlay(Circle().strokeBorder(.secondary, lineWidth: 0.5))
                            Text(opt.name).foregroundStyle(.primary)
                            Spacer()
                            if display.glassTintHex == opt.hex {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Liquid Glass Optics")
    }

    private func presetBtn(_ title: String, apply: @escaping (inout DisplaySetting) -> Void) -> some View {
        Button(title) {
            haptics.perform(.pop, enabled: display.enableUIHaptics)
            settingsStore.updateDisplaySetting(apply)
        }
        .buttonStyle(.bordered)
    }
}

private struct TypographySubPage: View {
    let settingsStore: any SettingsStoring
    let haptics: any HapticPerforming

    @State private var showFontImporter = false
    @State private var fontError: String? = nil

    private var display: DisplaySetting { settingsStore.displaySetting }
    private let presetFonts = ["", "Georgia", "Palatino", "Baskerville", "Avenir Next", "Menlo"]

    var body: some View {
        List {
            if let fontError {
                Section { Text(fontError).foregroundStyle(.red).font(.caption) }
            }

            Section("Scale") {
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(format: "Message Font Scale (%.2fx)", display.fontSizeRatio))
                    DomChatSlider(
                        value: Binding(get: { display.fontSizeRatio }, set: { v in settingsStore.updateDisplaySetting { $0.fontSizeRatio = v } }),
                        in: 0.75...1.45,
                        step: 0.05,
                        display: display,
                        valueFormatter: { String(format: "%.2fx", $0) }
                    )
                }
            }

            Section("Font Family") {
                ForEach(presetFonts, id: \.self) { fontName in
                    Button {
                        settingsStore.updateDisplaySetting { $0.customFontName = fontName.isEmpty ? nil : fontName }
                        haptics.perform(.tick, enabled: display.enableUIHaptics)
                    } label: {
                        HStack {
                            Text(fontName.isEmpty ? "System Default (SF Pro)" : fontName)
                                .font(fontName.isEmpty ? .body : .custom(fontName, size: 16))
                                .foregroundStyle(.primary)
                            Spacer()
                            if (display.customFontName ?? "") == fontName {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                    }
                }

                Button {
                    showFontImporter = true
                } label: {
                    Label("Import Custom Font (.ttf / .otf)", systemImage: "text.badge.plus")
                }
            }

            Section("Roleplay Color Overrides") {
                TextField("Dialogue Color Hex (e.g. #86D6BE)", text: Binding(
                    get: { display.customDialogueColorHex ?? "" },
                    set: { val in settingsStore.updateDisplaySetting { $0.customDialogueColorHex = val.isEmpty ? nil : val } }
                ))
                TextField("Action *...* Color Hex (e.g. #A5A5B0)", text: Binding(
                    get: { display.customActionColorHex ?? "" },
                    set: { val in settingsStore.updateDisplaySetting { $0.customActionColorHex = val.isEmpty ? nil : val } }
                ))
                TextField("User Message Color Hex", text: Binding(
                    get: { display.customUserTextColorHex ?? "" },
                    set: { val in settingsStore.updateDisplaySetting { $0.customUserTextColorHex = val.isEmpty ? nil : val } }
                ))
            }
        }
        .navigationTitle("Typography & Colors")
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
                       let postScriptName = cgFont.postScriptName as String? {
                        settingsStore.updateDisplaySetting { $0.customFontName = postScriptName }
                    }
                }
            } catch {
                fontError = error.localizedDescription
            }
        }
    }
}

private struct WallpaperSubPage: View {
    let settingsStore: any SettingsStoring
    @Binding var selectedWallpaperItem: PhotosPickerItem?

    private var display: DisplaySetting { settingsStore.displaySetting }

    var body: some View {
        List {
            Section("Global Wallpaper") {
                PhotosPicker(selection: $selectedWallpaperItem, matching: .images) {
                    Label("Choose Wallpaper from Photos", systemImage: "photo.on.rectangle")
                }

                if let path = display.globalBackgroundPath {
                    if let uiImg = UIImage(contentsOfFile: path) {
                        Image(uiImage: uiImg)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 150)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    Button("Clear Wallpaper", role: .destructive) {
                        settingsStore.updateDisplaySetting { $0.globalBackgroundPath = nil }
                    }
                }
            }

            Section("Wallpaper Blending") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Dim Overlay (\(Int(display.globalBackgroundDim * 100))%)")
                    DomChatSlider(
                        value: Binding(get: { display.globalBackgroundDim }, set: { v in settingsStore.updateDisplaySetting { $0.globalBackgroundDim = v } }),
                        in: 0...0.92,
                        display: display
                    )
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Wallpaper Blur (\(Int(display.globalBackgroundBlur))pt)")
                    DomChatSlider(
                        value: Binding(get: { display.globalBackgroundBlur }, set: { v in settingsStore.updateDisplaySetting { $0.globalBackgroundBlur = v } }),
                        in: 0...40,
                        step: 1,
                        display: display,
                        valueFormatter: { "\(Int($0))pt" }
                    )
                }
            }
        }
        .navigationTitle("Chat Wallpaper")
    }
}
