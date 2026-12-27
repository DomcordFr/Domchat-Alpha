import SwiftUI
import UIKit
import AVFoundation
import DomChatContracts
import DomChatDesignSystem

// MARK: - 1. Interface Customization (`SettingUICustomizationPage`, Spec §8.4)

public struct ChatsSettingsView: View {
    private let settingsStore: any SettingsStoring
    private let haptics: any HapticPerforming

    public init(settingsStore: any SettingsStoring, haptics: any HapticPerforming) {
        self.settingsStore = settingsStore
        self.haptics = haptics
    }

    private var display: DisplaySetting { settingsStore.displaySetting }

    public var body: some View {
        DomChatOneUIScaffold(title: "Chat Layout & Motion") {
            VStack(spacing: 16) {
                DomChatSettingsGroup(title: "New Chat") {
                    DomChatSettingItem(title: "Header Style", subtitle: display.newChatHeaderStyle.displayName, showDivider: display.newChatHeaderStyle != .none) {
                        Picker("", selection: binding(\.newChatHeaderStyle)) {
                            ForEach(NewChatHeaderStyle.allCases) { s in Text(s.displayName).tag(s) }
                        }
                        .labelsHidden()
                        .tint(.white)
                    }
                    if display.newChatHeaderStyle != .none {
                        DomChatSettingItem(title: "Show Avatar in Header") {
                            DomChatGlassSwitch(isOn: binding(\.showNewChatAvatar))
                        }
                    }
                    DomChatSettingItem(title: "New Chat Content", subtitle: display.newChatContentStyle.displayName, showDivider: false) {
                        Picker("", selection: binding(\.newChatContentStyle)) {
                            ForEach(NewChatContentStyle.allCases) { s in Text(s.displayName).tag(s) }
                        }
                        .labelsHidden()
                        .tint(.white)
                    }
                }

                DomChatSettingsGroup(title: "Chat Settings") {
                    switchRow("Blurred UI Elements", isOn: binding(\.enableBlurEffect))
                    switchRow("Move Chat Toolbar to Bottom", isOn: binding(\.chatToolbarAtBottom))
                    switchRow("Next Message Suggestions", isOn: binding(\.showQuickReplySuggestions))
                    switchRow("Show Character Avatar and Name", isOn: binding(\.showModelName))
                    switchRow("Message Bubbles for Characters", isOn: binding(\.showAssistantBubbles))
                    switchRow("Show Token Statistics", isOn: binding(\.showTokenUsage))
                    switchRow("Auto Collapse Thinking", isOn: binding(\.autoCloseThinking))
                    switchRow("Reasoning Preview", isOn: binding(\.reasoningPreviewEnabled))
                    switchRow("Show Context Stacks", isOn: binding(\.showContextStacks), showDivider: false)
                }

                DomChatSettingsGroup(title: "AI Streaming Animation") {
                    switchRow("Smooth Fade-in Animation", isOn: binding(\.enableStreamingFadeIn), showDivider: display.enableStreamingFadeIn)
                    if display.enableStreamingFadeIn {
                        switchRow("Continuous Fluid Stream", isOn: binding(\.streamingContinuousFluid))
                        VStack(spacing: 10) {
                            DomChatSlider(
                                value: Binding(
                                    get: { Double(display.streamingFadeDurationMs) },
                                    set: { v in settingsStore.updateDisplaySetting { $0.streamingFadeDurationMs = Int(v.rounded()) } }
                                ),
                                in: 100...1200,
                                step: 50,
                                label: "Fade Duration",
                                display: display,
                                haptics: haptics,
                                valueFormatter: { "\(Int($0)) ms" }
                            )
                            DomChatSlider(
                                value: binding(\.streamingFadeOpacity),
                                in: 0.0...0.7,
                                step: 0.05,
                                label: "Starting Opacity",
                                display: display,
                                haptics: haptics,
                                valueFormatter: { "\(Int(($0 * 100).rounded()))%" }
                            )
                        }
                        .padding(14)
                    }
                }

                DomChatSettingsGroup(title: "Message Jumper") {
                    switchRow("Show Message Jumper", isOn: binding(\.showMessageJumper))
                    switchRow("Place Jumper on Left Side", isOn: binding(\.messageJumperOnLeft), showDivider: false)
                }

                DomChatSettingsGroup(title: "Haptics") {
                    switchRow("Haptic Feedback", isOn: binding(\.enableHapticFeedback))
                    switchRow("UI Haptic Feedback", isOn: binding(\.enableUIHaptics), showDivider: false)
                }

                DomChatSettingsGroup(title: "Code Blocks") {
                    switchRow("Word Wrap", isOn: binding(\.codeBlockWordWrap))
                    switchRow("Auto Collapse Code Blocks", isOn: binding(\.codeBlockAutoCollapse), showDivider: false)
                }

                DomChatSettingsGroup(title: "Font Size & Scale") {
                    VStack(spacing: 12) {
                        DomChatSlider(
                            value: binding(\.fontSizeRatio),
                            in: 0.5...2.0,
                            step: 0.125,
                            label: "Chat Text Scale",
                            stickyPoints: [1.0],
                            display: display,
                            haptics: haptics,
                            valueFormatter: { "\(Int(($0 * 100).rounded()))%" }
                        )
                        Text("*Action* \"This live preview reflects your message scale.\"")
                            .font(.system(size: 15.5 * display.fontSizeRatio))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .padding(14)
                }

                DomChatSettingsGroup(title: "Advanced") {
                    switchRow("Display Context Token Summary", isOn: binding(\.showContextTokenSummary), showDivider: false)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<DisplaySetting, T>) -> Binding<T> {
        Binding(
            get: { settingsStore.displaySetting[keyPath: keyPath] },
            set: { val in settingsStore.updateDisplaySetting { $0[keyPath: keyPath] = val } }
        )
    }

    private func switchRow(_ title: String, isOn: Binding<Bool>, showDivider: Bool = true) -> some View {
        DomChatSettingItem(title: title, showDivider: showDivider) {
            DomChatGlassSwitch(isOn: isOn)
        }
    }
}

// MARK: - 2. Context & Token Budget (`SettingContextBudgetPage`, Spec §8.10)

public struct ContextBudgetSettingsView: View {
    private let settingsStore: any SettingsStoring

    private let windowPresets: [(label: String, tokens: Int)] = [
        ("8k", 8_192),
        ("16k", 16_384),
        ("32k", 32_768),
        ("64k", 65_536),
        ("128k", 131_072),
        ("200k", 204_800),
    ]

    public init(settingsStore: any SettingsStoring) {
        self.settingsStore = settingsStore
    }

    private var budget: ContextBudgetConfig { settingsStore.displaySetting.contextBudgetConfig }
    private var display: DisplaySetting { settingsStore.displaySetting }

    public var body: some View {
        DomChatOneUIScaffold(title: "Context Budget") {
            VStack(spacing: 16) {
                DomChatSettingsGroup(title: "Window Presets") {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(windowPresets, id: \.tokens) { preset in
                            let selected = budget.maxContextTokens == preset.tokens
                            Button {
                                settingsStore.updateDisplaySetting { $0.contextBudgetConfig.maxContextTokens = preset.tokens }
                            } label: {
                                Text(preset.label)
                                    .font(.subheadline.weight(selected ? .bold : .medium))
                                    .foregroundStyle(selected ? .white : .white.opacity(0.65))
                                    .frame(maxWidth: .infinity).frame(height: 40)
                                    .background(Color.white.opacity(selected ? 0.14 : 0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(selected ? DomChatTokens.specularBorderGradient : DomChatTokens.specularBorderSubtle, lineWidth: selected ? 1.25 : 0.5)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(14)
                }

                // Live Tri-Color Allocation Bar
                DomChatSettingsGroup(title: "Budget Split Overview") {
                    VStack(spacing: 12) {
                        GeometryReader { geo in
                            let w = max(1, geo.size.width)
                            let histFrac = CGFloat(budget.chatHistoryBudgetPercent) / 100.0
                            let memFrac = CGFloat(budget.memoryLorebookBudgetPercent) / 100.0
                            let sysFrac = max(0.05, 1.0 - histFrac - memFrac)
                            HStack(spacing: 2) {
                                Capsule().fill(Color(rgbHex: 0x8B5CF6)).frame(width: w * sysFrac)
                                Capsule().fill(Color(rgbHex: 0x10B981)).frame(width: w * histFrac)
                                Capsule().fill(Color(rgbHex: 0xF59E0B)).frame(width: w * memFrac)
                            }
                        }
                        .frame(height: 36)

                        let sysPct = max(5, 100 - budget.chatHistoryBudgetPercent - budget.memoryLorebookBudgetPercent)
                        let sysTok = budget.maxContextTokens * sysPct / 100
                        let histTok = budget.maxContextTokens * budget.chatHistoryBudgetPercent / 100
                        let memTok = budget.maxContextTokens * budget.memoryLorebookBudgetPercent / 100
                        HStack(spacing: 10) {
                            legendDot(Color(rgbHex: 0x8B5CF6), "Sys \(sysPct)% (\(sysTok / 1024)k)")
                            legendDot(Color(rgbHex: 0x10B981), "Hist \(budget.chatHistoryBudgetPercent)% (\(histTok / 1024)k)")
                            legendDot(Color(rgbHex: 0xF59E0B), "Mem \(budget.memoryLorebookBudgetPercent)% (\(memTok / 1024)k)")
                        }
                    }
                    .padding(14)
                }

                DomChatSettingsGroup(title: "Capacity & Response Sliders") {
                    VStack(spacing: 12) {
                        DomChatSlider(
                            value: Binding(
                                get: { Double(budget.maxContextTokens) },
                                set: { v in settingsStore.updateDisplaySetting { $0.contextBudgetConfig.maxContextTokens = Int(v.rounded()) } }
                            ),
                            in: 4_096...262_144,
                            step: 4_096,
                            label: "Window Capacity",
                            display: display,
                            valueFormatter: { "\(Int($0 / 1000))k tok" }
                        )

                        DomChatSlider(
                            value: Binding(
                                get: { Double(budget.maxResponseTokens) },
                                set: { v in settingsStore.updateDisplaySetting { $0.contextBudgetConfig.maxResponseTokens = Int(v.rounded()) } }
                            ),
                            in: 512...16_384,
                            step: 256,
                            label: "Max Response Tokens",
                            display: display,
                            valueFormatter: { "\(Int($0)) tok" }
                        )

                        DomChatSlider(
                            value: Binding(
                                get: { Double(budget.chatHistoryBudgetPercent) },
                                set: { v in
                                    let maxAllowed = max(15, 95 - budget.memoryLorebookBudgetPercent)
                                    let clamped = min(maxAllowed, max(15, Int(v.rounded())))
                                    settingsStore.updateDisplaySetting { d in
                                        d.contextBudgetConfig.chatHistoryBudgetPercent = clamped
                                        d.contextBudgetConfig.characterSystemBudgetPercent = max(5, 100 - clamped - d.contextBudgetConfig.memoryLorebookBudgetPercent)
                                    }
                                }
                            ),
                            in: 15...80,
                            step: 5,
                            label: "Chat History Budget",
                            accent: Color(rgbHex: 0x10B981),
                            display: display,
                            valueFormatter: { "\(Int($0))%" }
                        )

                        DomChatSlider(
                            value: Binding(
                                get: { Double(budget.memoryLorebookBudgetPercent) },
                                set: { v in
                                    let maxAllowed = max(5, 95 - budget.chatHistoryBudgetPercent)
                                    let clamped = min(maxAllowed, max(5, Int(v.rounded())))
                                    settingsStore.updateDisplaySetting { d in
                                        d.contextBudgetConfig.memoryLorebookBudgetPercent = clamped
                                        d.contextBudgetConfig.characterSystemBudgetPercent = max(5, 100 - d.contextBudgetConfig.chatHistoryBudgetPercent - clamped)
                                    }
                                }
                            ),
                            in: 5...50,
                            step: 5,
                            label: "Memory & Lorebooks",
                            accent: Color(rgbHex: 0xF59E0B),
                            display: display,
                            valueFormatter: { "\(Int($0))%" }
                        )
                    }
                    .padding(14)
                }

                DomChatSettingsGroup(title: "Compaction & Overflow") {
                    DomChatSettingItem(title: "Auto-Prune Overflow History", showDivider: false) {
                        DomChatGlassSwitch(isOn: Binding(
                            get: { budget.autoPruneOverflow },
                            set: { v in settingsStore.updateDisplaySetting { $0.contextBudgetConfig.autoPruneOverflow = v } }
                        ))
                    }
                    DomChatSettingItem(title: "Auto-Compaction", subtitle: "Summarize older turns before hitting cap", showDivider: budget.enableCompaction) {
                        DomChatGlassSwitch(isOn: Binding(
                            get: { budget.enableCompaction },
                            set: { v in settingsStore.updateDisplaySetting { $0.contextBudgetConfig.enableCompaction = v } }
                        ))
                    }
                    if budget.enableCompaction {
                        DomChatSlider(
                            value: Binding(
                                get: { Double(budget.compactionThresholdPercent) },
                                set: { v in settingsStore.updateDisplaySetting { $0.contextBudgetConfig.compactionThresholdPercent = Int(v.rounded()) } }
                            ),
                            in: 50...95,
                            step: 1,
                            label: "Compaction Threshold",
                            display: display,
                            valueFormatter: { "\(Int($0))%" }
                        )
                        .padding(14)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func legendDot(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.75))
        }
    }
}

// MARK: - 3. Text Styling Rules (`SettingRpOptimizationsPage`, Spec §8.6)

public struct RpOptimizationsSettingsView: View {
    private let settingsStore: any SettingsStoring
    @State private var showRuleDialog = false
    @State private var editingRule: RpStyleRule? = nil

    public init(settingsStore: any SettingsStoring) {
        self.settingsStore = settingsStore
    }

    private var display: DisplaySetting { settingsStore.displaySetting }

    public var body: some View {
        DomChatOneUIScaffold(
            title: "Text Styling Rules",
            trailing: {
                Button {
                    editingRule = RpStyleRule(pattern: "*", colorHex: "#87CEEB")
                    showRuleDialog = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(Color.black, in: Circle())
                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
            }
        ) {
            VStack(spacing: 16) {
                // Live Roleplay Preview Card
                DomChatSettingsGroup(title: "Live Roleplay Preview") {
                    VStack(alignment: .leading, spacing: 8) {
                        RoleplayRichTextView(
                            text: "*She glances across the dimly lit tavern.* \"So you actually came.\" ~Maybe this changes everything.~ **Wait!**",
                            display: display,
                            palette: DomChatThemePalette.resolve(id: display.themeId, dark: true, isOled: true)
                        )
                    }
                    .padding(16)
                }

                // Assistant Prefill + Continue / Impersonate Prompts
                DomChatSettingsGroup(title: "Roleplay Prompts") {
                    DomChatSettingItem(title: "Enable Assistant Prefill", showDivider: false) {
                        DomChatGlassSwitch(isOn: Binding(
                            get: { display.rpPrefillEnabled },
                            set: { v in settingsStore.updateDisplaySetting { $0.rpPrefillEnabled = v } }
                        ))
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        if display.rpPrefillEnabled {
                            styledEditor("Prefill Text", text: Binding(
                                get: { display.rpPrefillText },
                                set: { v in settingsStore.updateDisplaySetting { $0.rpPrefillText = v } }
                            ))
                        }
                        styledEditor("Continue Prompt", text: Binding(
                            get: { display.rpContinuePrompt },
                            set: { v in settingsStore.updateDisplaySetting { $0.rpContinuePrompt = v } }
                        ))
                        styledEditor("Impersonate Prompt", text: Binding(
                            get: { display.rpImpersonatePrompt },
                            set: { v in settingsStore.updateDisplaySetting { $0.rpImpersonatePrompt = v } }
                        ))
                    }
                    .padding(14)
                }

                DomChatSettingsGroup(title: "Style Rules (\(display.rpStyleRules.count))") {
                    if display.rpStyleRules.isEmpty {
                        DomChatSettingItem(
                            icon: "paintbrush.pointed.fill",
                            title: "No styling rules yet",
                            subtitle: "Tap + above to highlight *actions*, \"dialogue\", ~thoughts~, or **emphasis**.",
                            showDivider: false,
                            action: {
                                editingRule = RpStyleRule(pattern: "*", colorHex: "#87CEEB")
                                showRuleDialog = true
                            }
                        )
                    } else {
                        ForEach(Array(display.rpStyleRules.enumerated()), id: \.element.id) { idx, rule in
                            DomChatSettingItem(
                                title: rule.pattern,
                                subtitle: rule.colorHex,
                                showDivider: idx < display.rpStyleRules.count - 1,
                                action: {
                                    editingRule = rule
                                    showRuleDialog = true
                                }
                            ) {
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(Color(cssHex: rule.colorHex) ?? .white)
                                        .frame(width: 20, height: 20)
                                    Button(role: .destructive) {
                                        settingsStore.updateDisplaySetting { d in d.rpStyleRules.removeAll { $0.id == rule.id } }
                                    } label: {
                                        Image(systemName: "trash").font(.caption).foregroundStyle(.red)
                                    }
                                    .buttonStyle(.plain)
                                    DomChatGlassSwitch(
                                        isOn: Binding(
                                            get: { settingsStore.displaySetting.rpStyleRules.first(where: { $0.id == rule.id })?.enabled ?? rule.enabled },
                                            set: { val in
                                                settingsStore.updateDisplaySetting { d in
                                                    if let i = d.rpStyleRules.firstIndex(where: { $0.id == rule.id }) {
                                                        d.rpStyleRules[i].enabled = val
                                                    }
                                                }
                                            }
                                        )
                                    )
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .domChatKeyboardDoneToolbar()
        .sheet(isPresented: $showRuleDialog) {
            if let rule = editingRule {
                RpStyleRuleDialogSheet(
                    initialRule: rule,
                    onSave: { updated in
                        settingsStore.updateDisplaySetting { d in
                            if let i = d.rpStyleRules.firstIndex(where: { $0.id == updated.id }) {
                                d.rpStyleRules[i] = updated
                            } else {
                                d.rpStyleRules.append(updated)
                            }
                        }
                        showRuleDialog = false
                    },
                    onCancel: { showRuleDialog = false }
                )
                .presentationDetents([.fraction(0.75), .large])
                .presentationDragIndicator(.hidden)
            }
        }
    }

    private func styledEditor(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.65))
            TextField(label, text: text, axis: .vertical)
                .lineLimit(2...5)
                .padding(10)
                .foregroundStyle(.white)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}

private struct RpStyleRuleDialogSheet: View {
    let initialRule: RpStyleRule
    let onSave: (RpStyleRule) -> Void
    let onCancel: () -> Void

    @State private var pattern: String = "*"
    @State private var hexColor: String = "#87CEEB"
    @State private var red: Double = 135
    @State private var green: Double = 206
    @State private var blue: Double = 235

    private let presets: [(name: String, pattern: String, hex: String)] = [
        ("Plain Text", "plain", "#E5E5EA"),
        ("Actions (*...*)", "*", "#87CEEB"),
        ("Dialogue (\"...\")", "\"", "#FFD700"),
        ("Thoughts (~...~)", "~", "#FFB6C1"),
        ("Emphasis (**...**)", "**", "#FF6B6B"),
        ("Quotes (>)", ">", "#90EE90"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Style Rule", subtitle: "Delimiter pattern & color", onClose: onCancel)

            ScrollView {
                VStack(spacing: 14) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(presets, id: \.name) { p in
                                Button {
                                    pattern = p.pattern
                                    applyHex(p.hex)
                                } label: {
                                    HStack(spacing: 6) {
                                        Circle().fill(Color(cssHex: p.hex) ?? .white).frame(width: 10, height: 10)
                                        Text(p.name).font(.caption.weight(.semibold))
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.08), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    DomChatSettingsGroup {
                        VStack(spacing: 12) {
                            TextField("Pattern (e.g. *, \", ~)", text: $pattern)
                                .padding(12)
                                .foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))

                            HStack(spacing: 10) {
                                Circle().fill(Color(cssHex: hexColor) ?? .white).frame(width: 24, height: 24)
                                TextField("Color Hex", text: $hexColor)
                                    .autocorrectionDisabled()
                                    .textInputAutocapitalization(.never)
                                    .padding(10)
                                    .foregroundStyle(.white)
                                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            }

                            // 6 quick color swatches matching Android RpStyleRuleDialog
                            HStack(spacing: 10) {
                                ForEach(["#E5E5EA", "#87CEEB", "#FFD700", "#FFB6C1", "#FF6B6B", "#90EE90"], id: \.self) { swatch in
                                    Button {
                                        applyHex(swatch)
                                    } label: {
                                        Circle()
                                            .fill(Color(cssHex: swatch) ?? .white)
                                            .frame(width: 26, height: 26)
                                            .overlay(
                                                Circle().strokeBorder(hexColor.uppercased() == swatch ? Color.white : Color.clear, lineWidth: 2)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                                Spacer()
                            }

                            DomChatSlider(value: $red, in: 0...255, step: 1, label: "Red", accent: .red, valueFormatter: { "\(Int($0))" }, onLiveChange: { _ in syncHexFromRGB() })
                            DomChatSlider(value: $green, in: 0...255, step: 1, label: "Green", accent: .green, valueFormatter: { "\(Int($0))" }, onLiveChange: { _ in syncHexFromRGB() })
                            DomChatSlider(value: $blue, in: 0...255, step: 1, label: "Blue", accent: .blue, valueFormatter: { "\(Int($0))" }, onLiveChange: { _ in syncHexFromRGB() })
                        }
                        .padding(14)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)

            HStack(spacing: 12) {
                Button("Cancel", action: onCancel)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Color.white.opacity(0.10), in: Capsule())
                    .buttonStyle(.plain)

                Button("Save") {
                    syncHexFromRGB()
                    var updated = initialRule
                    updated.pattern = pattern.trimmingCharacters(in: .whitespaces)
                    updated.colorHex = hexColor
                    onSave(updated)
                }
                .font(.system(size: 15, weight: .bold))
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
        .onAppear {
            pattern = initialRule.pattern
            applyHex(initialRule.colorHex)
        }
    }

    private func applyHex(_ hex: String) {
        hexColor = hex
        let clean = hex.replacingOccurrences(of: "#", with: "")
        if clean.count == 6, let val = UInt32(clean, radix: 16) {
            red = Double((val >> 16) & 0xFF)
            green = Double((val >> 8) & 0xFF)
            blue = Double(val & 0xFF)
        }
    }

    private func syncHexFromRGB() {
        hexColor = String(format: "#%02X%02X%02X", Int(red), Int(green), Int(blue))
    }
}

// MARK: - 4. Legacy Prompt Injections Compatibility View

public struct PromptInjectionsSettingsView: View {
    private let settingsStore: any SettingsStoring
    @Environment(\.domChatPalette) private var palette
    @State private var name = ""
    @State private var content = ""
    @State private var role: PresetBlockRole = .system
    @State private var depth: Double = 2
    @State private var pendingDeleteId: String? = nil

    public init(settingsStore: any SettingsStoring) {
        self.settingsStore = settingsStore
    }

    public var body: some View {
        DomChatOneUIScaffold(title: "Prompt Injections") {
            VStack(spacing: 14) {
                DomChatSettingsGroup(title: "Add Depth Injection", cornerRadius: 16) {
                    VStack(spacing: 10) {
                        TextField("Name (e.g. Style Reminder)", text: $name)
                            .padding(10)
                            .foregroundStyle(.white)
                            .background(Color.black, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                        TextField("Content (supports {{char}}, {{user}})", text: $content, axis: .vertical)
                            .lineLimit(3...6)
                            .padding(10)
                            .foregroundStyle(.white)
                            .background(Color.black, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                        DomChatSegmentedTabs(
                            tabs: [PresetBlockRole.system, PresetBlockRole.user, PresetBlockRole.assistant],
                            selection: $role,
                            height: 36,
                            label: { $0.rawValue.capitalized }
                        )
                        DomChatSlider(value: $depth, in: 0...20, step: 1, label: "Depth", valueFormatter: { "\(Int($0)) from end" })
                        Button {
                            let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            settingsStore.globalPromptInjections.append(
                                PromptInjection(
                                    name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Injection" : name.trimmingCharacters(in: .whitespacesAndNewlines),
                                    content: trimmed,
                                    role: role,
                                    depth: Int(depth.rounded()),
                                    enabled: true
                                )
                            )
                            name = ""
                            content = ""
                            DomChatToastCenter.shared.show("Added prompt injection", style: .success)
                        } label: {
                            Text("Add Injection")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity).frame(height: 44)
                                .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderGradient, lineWidth: 0.7))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(14)
                }

                DomChatSettingsGroup(title: "Active Depth Injections (\(settingsStore.globalPromptInjections.count))", cornerRadius: 16) {
                    if settingsStore.globalPromptInjections.isEmpty {
                        DomChatSettingItem(
                            icon: "pin",
                            iconColor: .white,
                            title: "No Prompt Injections",
                            subtitle: "Add a global injection above to insert directives at a fixed chat depth.",
                            showDivider: false
                        )
                    } else {
                        ForEach(Array(settingsStore.globalPromptInjections.enumerated()), id: \.element.id) { _, inj in
                            DomChatPhysicsSwipeToDelete(
                                baseCornerRadius: 12,
                                onDelete: {
                                    settingsStore.globalPromptInjections.removeAll { $0.id == inj.id }
                                }
                            ) {
                                DomChatSettingItem(
                                    title: inj.name,
                                    subtitle: "\(inj.role.rawValue.uppercased()) · Depth \(inj.depth)",
                                    showDivider: false
                                ) {
                                    DomChatGlassSwitch(
                                        isOn: Binding(
                                            get: { settingsStore.globalPromptInjections.first(where: { $0.id == inj.id })?.enabled ?? inj.enabled },
                                            set: { val in
                                                if let i = settingsStore.globalPromptInjections.firstIndex(where: { $0.id == inj.id }) {
                                                    settingsStore.globalPromptInjections[i].enabled = val
                                                }
                                            }
                                        )
                                    )
                                }
                                .background(Color.black)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .domChatDestructiveConfirm(
            isPresented: Binding(get: { pendingDeleteId != nil }, set: { if !$0 { pendingDeleteId = nil } }),
            title: "Delete Injection?",
            message: "Remove this global depth injection?",
            confirmLabel: "Delete"
        ) {
            if let id = pendingDeleteId {
                settingsStore.globalPromptInjections.removeAll { $0.id == id }
            }
            pendingDeleteId = nil
        }
    }
}

// MARK: - 5. Voice & Cloud TTS Settings (`SettingTTSPage`, 11 Presets, Filters & Detail Sheet)

public struct TTSSettingsView: View {
    private let settingsStore: any SettingsStoring
    private let keychain: any KeychainStoring
    private let speechSynthesizer: any SpeechSynthesizing
    private let embeddedInProvidersHub: Bool

    @State private var editingProviderId: UUID? = nil
    @State private var showAddTTSProvider = false
    @State private var showFilterSettings = false

    public init(
        settingsStore: any SettingsStoring,
        keychain: any KeychainStoring,
        speechSynthesizer: any SpeechSynthesizing,
        embeddedInProvidersHub: Bool = false
    ) {
        self.settingsStore = settingsStore
        self.keychain = keychain
        self.speechSynthesizer = speechSynthesizer
        self.embeddedInProvidersHub = embeddedInProvidersHub
    }

    private var display: DisplaySetting { settingsStore.displaySetting }

    public var body: some View {
        ZStack(alignment: .bottomTrailing) {
            DomChatOneUIScaffold(
                title: "TTS Providers",
                bottomChinHeight: embeddedInProvidersHub ? 84 : 72,
                showBackButton: !embeddedInProvidersHub
            ) {
                VStack(spacing: 16) {
                    DomChatSettingsGroup(title: "Playback & Tuning") {
                        DomChatSettingItem(title: "Autoplay Mode", subtitle: display.ttsAutoplayMode.displayName) {
                            Picker("", selection: Binding(
                                get: { display.ttsAutoplayMode },
                                set: { v in settingsStore.updateDisplaySetting { $0.ttsAutoplayMode = v } }
                            )) {
                                ForEach(TtsAutoplayMode.allCases) { m in Text(m.displayName).tag(m) }
                            }
                            .labelsHidden()
                            .tint(.white)
                        }
                        VStack(spacing: 10) {
                            DomChatSlider(
                                value: Binding(get: { display.ttsSpeechRate }, set: { v in settingsStore.updateDisplaySetting { $0.ttsSpeechRate = v } }),
                                in: 0.25...0.75,
                                step: 0.05,
                                label: "Speech Rate",
                                display: display,
                                valueFormatter: { String(format: "%.2fx", $0) }
                            )
                            DomChatSlider(
                                value: Binding(get: { display.ttsPitch }, set: { v in settingsStore.updateDisplaySetting { $0.ttsPitch = v } }),
                                in: 0.7...1.5,
                                step: 0.05,
                                label: "Voice Pitch",
                                display: display,
                                valueFormatter: { String(format: "%.2fx", $0) }
                            )
                        }
                        .padding(14)

                        DomChatSettingItem(
                            icon: "play.circle.fill",
                            iconColor: Color(rgbHex: 0x34C759),
                            title: "Test Active Voice",
                            subtitle: "\"Hello, this is what this voice sounds like.\"",
                            showDivider: false,
                            action: {
                                let prov = settingsStore.activeTTSProvider()
                                let key = prov.flatMap { keychain.loadSecret(forKey: "tts.\($0.id.uuidString)") }
                                speechSynthesizer.speak(
                                    "Hello, this is what this voice sounds like.",
                                    provider: prov,
                                    apiKey: key,
                                    rate: display.ttsSpeechRate,
                                    pitch: display.ttsPitch
                                )
                            }
                        )
                    }

                    DomChatSettingsGroup(title: "TTS Providers (\(settingsStore.ttsProviders.count))") {
                        ForEach(Array(settingsStore.ttsProviders.enumerated()), id: \.element.id) { idx, prov in
                            let isSelected = settingsStore.activeTTSProvider()?.id == prov.id
                            DomChatSettingItem(
                                title: prov.name,
                                subtitle: "\(prov.kind.displayName) · \(prov.voices.count) saved voices",
                                showDivider: idx < settingsStore.ttsProviders.count - 1,
                                action: { editingProviderId = prov.id }
                            ) {
                                HStack(spacing: 8) {
                                    if prov.kind == .system {
                                        Text("LOCAL")
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundStyle(Color(rgbHex: 0x34D399))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color(rgbHex: 0x34D399).opacity(0.16), in: Capsule())
                                    }
                                    if prov.kind != .system {
                                        Button(role: .destructive) {
                                            settingsStore.ttsProviders.removeAll { $0.id == prov.id }
                                            if settingsStore.activeTTSProviderId == prov.id {
                                                settingsStore.activeTTSProviderId = settingsStore.ttsProviders.first?.id
                                            }
                                            try? keychain.deleteSecret(forKey: "tts.\(prov.id.uuidString)")
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.caption)
                                                .foregroundStyle(Color(rgbHex: 0xE53935))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    Button {
                                        settingsStore.activeTTSProviderId = prov.id
                                    } label: {
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(isSelected ? .white : .white.opacity(0.35))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 76)
            }

            HStack(spacing: 10) {
                Button {
                    showFilterSettings = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.black, in: Circle())
                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                }
                .buttonStyle(.plain)

                Button {
                    showAddTTSProvider = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 46, height: 46)
                        .background(Color.black, in: Circle())
                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
            }
            .padding(.trailing, 16)
            .padding(.bottom, embeddedInProvidersHub ? 14 : 16)
        }
        .sheet(isPresented: $showAddTTSProvider) {
            AddTTSProviderSheet(
                onSelect: { preset in
                    let cfg = preset.toConfig()
                    settingsStore.ttsProviders.append(cfg)
                    showAddTTSProvider = false
                    editingProviderId = cfg.id
                },
                onClose: { showAddTTSProvider = false }
            )
            .presentationDetents([.fraction(0.85), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showFilterSettings) {
            TtsTextFilterSettingsSheet(settingsStore: settingsStore, onClose: { showFilterSettings = false })
                .presentationDetents([.fraction(0.75), .large])
                .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: Binding(
            get: { editingProviderId != nil },
            set: { if !$0 { editingProviderId = nil } }
        )) {
            if let pid = editingProviderId,
               let fallback = settingsStore.ttsProviders.first(where: { $0.id == pid }) {
                TTSProviderDetailSheet(
                    provider: Binding(
                        get: { settingsStore.ttsProviders.first(where: { $0.id == pid }) ?? fallback },
                        set: { updated in
                            if let i = settingsStore.ttsProviders.firstIndex(where: { $0.id == pid }) {
                                settingsStore.ttsProviders[i] = updated
                            }
                        }
                    ),
                    keychain: keychain,
                    speechSynthesizer: speechSynthesizer,
                    display: display,
                    onDone: { editingProviderId = nil }
                )
            }
        }
    }
}

private struct AddTTSProviderSheet: View {
    let onSelect: (TTSProviderPreset) -> Void
    let onClose: () -> Void
    @State private var searchQuery = ""

    private var filtered: [TTSProviderPreset] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return DomChatCatalog.fallbackTTSPresets }
        return DomChatCatalog.fallbackTTSPresets.filter {
            $0.name.lowercased().contains(q) || $0.description.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Add TTS Provider", subtitle: "11 speech synthesis presets", onClose: onClose)
            DomChatSearchBar(text: $searchQuery, placeholder: "Search TTS providers...")
                .padding(16)
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(filtered) { preset in
                        Button { onSelect(preset) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: preset.isBuiltInSystem ? "iphone.and.arrow.forward" : "waveform")
                                    .font(.system(size: 20))
                                    .foregroundStyle(.white)
                                    .frame(width: 34, height: 34)
                                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.name).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                                    Text(preset.description).font(.caption).foregroundStyle(.white.opacity(0.60)).lineLimit(2)
                                }
                                Spacer()
                                Image(systemName: "plus").foregroundStyle(.white.opacity(0.65))
                            }
                            .padding(14)
                            .background(Color.black, in: RoundedRectangle(cornerRadius: 15))
                            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .domChatFadeEdges(topHeight: 16, bottomHeight: 48)
        }
        .background(Color.black.ignoresSafeArea())
    }
}

private struct TtsTextFilterSettingsSheet: View {
    let settingsStore: any SettingsStoring
    let onClose: () -> Void
    @State private var pattern = ""
    @State private var replacement = ""
    @State private var readOnlyScope = false

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "TTS Text Filters", subtitle: "Strip or rewrite patterns before speech synthesis", onClose: onClose)
            ScrollView {
                VStack(spacing: 14) {
                    DomChatSettingsGroup(title: "New Regex Filter") {
                        VStack(spacing: 10) {
                            TextField("Regex pattern (e.g. \\*[^*]+\\*)", text: $pattern)
                                .padding(10)
                                .foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            TextField("Replacement (leave blank to strip)", text: $replacement)
                                .padding(10)
                                .foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            Toggle("Apply only during manual Read-Aloud", isOn: $readOnlyScope)
                                .tint(Color(rgbHex: 0x34C759))
                                .foregroundStyle(.white)
                            Button("Add Rule") {
                                guard !pattern.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                                settingsStore.ttsTextFilters.append(
                                    TtsFilterRule(pattern: pattern, replacement: replacement, isReadOnlyScope: readOnlyScope)
                                )
                                pattern = ""; replacement = ""
                            }
                            .domChatOledButtonStyle(emphasized: true)
                        }
                        .padding(14)
                    }

                    DomChatSettingsGroup(title: "Active Filters (\(settingsStore.ttsTextFilters.count))") {
                        ForEach(settingsStore.ttsTextFilters) { rule in
                            DomChatSettingItem(
                                title: rule.pattern,
                                subtitle: rule.isReadOnlyScope ? "Read-Only" : "Strip / All"
                            ) {
                                Button(role: .destructive) {
                                    settingsStore.ttsTextFilters.removeAll { $0.id == rule.id }
                                } label: { Image(systemName: "trash").foregroundStyle(.red) }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .domChatKeyboardDoneToolbar()
    }
}

private enum TTSDetailTab: String, CaseIterable, Identifiable {
    case configuration = "Configuration"
    case voices = "Voices"
    var id: String { rawValue }
}

private struct TTSProviderDetailSheet: View {
    @Binding var provider: TTSProviderConfig
    let keychain: any KeychainStoring
    let speechSynthesizer: any SpeechSynthesizing
    let display: DisplaySetting
    let onDone: () -> Void

    @State private var activeTab: TTSDetailTab = .configuration
    @State private var apiKey = ""
    @State private var editingVoice: TTSVoiceItem? = nil

    private var systemVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                DomChatSheetHeader(title: provider.name, subtitle: provider.kind.displayName, onClose: {
                    try? keychain.saveSecret(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "tts.\(provider.id.uuidString)")
                    onDone()
                })

                ScrollView {
                    if activeTab == .configuration {
                        VStack(spacing: 14) {
                            DomChatSettingsGroup(title: "Configuration") {
                                VStack(alignment: .leading, spacing: 10) {
                                    field("Display Name", text: $provider.name)
                                    if provider.kind == .system {
                                        DomChatSettingItem(title: "System Engine", subtitle: "\(systemVoices.count) English voices") {
                                            Text("SUCCESS")
                                                .font(.caption2.weight(.bold))
                                                .foregroundStyle(Color(rgbHex: 0x34D399))
                                        }
                                        Picker("System Voice", selection: $provider.voiceId) {
                                            ForEach(systemVoices, id: \.identifier) { v in
                                                Text("\(v.name) (\(v.language))").tag(v.identifier)
                                            }
                                        }
                                        .tint(.white)
                                    } else {
                                        field("Base URL", text: $provider.baseURL)
                                        field("Model ID", text: $provider.modelId)
                                        field("Default Voice ID", text: $provider.voiceId)
                                        if provider.kind == .playht {
                                            field("PlayHT User ID", text: $provider.userId)
                                        }
                                        SecureField("API Key (Keychain)", text: $apiKey)
                                            .padding(10)
                                            .foregroundStyle(.white)
                                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                                    }
                                }
                                .padding(14)
                            }
                        }
                        .padding(16)
                        .padding(.bottom, 86)
                    } else {
                        VStack(spacing: 12) {
                            ForEach(provider.voices) { v in
                                DomChatSettingsGroup {
                                    DomChatSettingItem(
                                        title: v.name,
                                        subtitle: "\(v.providerVoiceId) · \(v.locale) · \(String(format: "%.1fx", v.speed))",
                                        showDivider: false,
                                        action: { editingVoice = v }
                                    ) {
                                        HStack(spacing: 12) {
                                            Button {
                                                var previewProvider = provider
                                                previewProvider.voiceId = v.providerVoiceId
                                                if !v.modelOverride.isEmpty {
                                                    previewProvider.modelId = v.modelOverride
                                                }
                                                speechSynthesizer.speak(
                                                    "Hello, this is what this voice sounds like.",
                                                    provider: previewProvider,
                                                    apiKey: apiKey,
                                                    rate: v.speed * 0.5,
                                                    pitch: v.pitch
                                                )
                                            } label: {
                                                Image(systemName: "speaker.wave.2.fill").foregroundStyle(.white)
                                            }
                                            .buttonStyle(.plain)

                                            Button(role: .destructive) {
                                                provider.voices.removeAll { $0.id == v.id }
                                            } label: {
                                                Image(systemName: "trash").font(.caption).foregroundStyle(Color(rgbHex: 0xE53935))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                            Button("+ Add Custom Voice") {
                                editingVoice = TTSVoiceItem(name: "New Voice", providerVoiceId: provider.voiceId)
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity).frame(height: 46)
                            .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                            .buttonStyle(.plain)
                        }
                        .padding(16)
                        .padding(.bottom, 86)
                    }
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .background(Color.black.ignoresSafeArea())

            DomChatSegmentedTabs(tabs: TTSDetailTab.allCases, selection: $activeTab, height: 46, label: { $0.rawValue })
                .frame(width: 240)
                .padding(.bottom, 14)
        }
        .domChatKeyboardDoneToolbar()
        .onAppear {
            apiKey = keychain.loadSecret(forKey: "tts.\(provider.id.uuidString)") ?? ""
        }
        .sheet(item: $editingVoice) { v in
            VoiceEditorSheet(
                initialVoice: v,
                onSave: { updated in
                    if let idx = provider.voices.firstIndex(where: { $0.id == updated.id }) {
                        provider.voices[idx] = updated
                    } else {
                        provider.voices.append(updated)
                    }
                    editingVoice = nil
                },
                onCancel: { editingVoice = nil }
            )
            .presentationDetents([.fraction(0.85), .large])
            .presentationDragIndicator(.hidden)
        }
    }

    private func field(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.65))
            TextField(label, text: text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .padding(10)
                .foregroundStyle(.white)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

private struct VoiceEditorSheet: View {
    let initialVoice: TTSVoiceItem
    let onSave: (TTSVoiceItem) -> Void
    let onCancel: () -> Void

    @State private var draft: TTSVoiceItem

    init(initialVoice: TTSVoiceItem, onSave: @escaping (TTSVoiceItem) -> Void, onCancel: @escaping () -> Void) {
        self.initialVoice = initialVoice
        self.onSave = onSave
        self.onCancel = onCancel
        self._draft = State(initialValue: initialVoice)
    }

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: draft.name.isEmpty ? "Edit Voice" : draft.name, subtitle: "Voice parameters", onClose: onCancel)
            ScrollView {
                VStack(spacing: 12) {
                    DomChatSettingsGroup {
                        VStack(spacing: 12) {
                            vField("Name", text: $draft.name)
                            vField("Provider Voice ID", text: $draft.providerVoiceId)
                            vField("Locale", text: $draft.locale)
                            vField("Model Override", text: $draft.modelOverride)
                            vField("Emotion (MiniMax)", text: $draft.emotion)
                            vField("Language Type (Qwen)", text: $draft.languageType)
                            DomChatSlider(value: $draft.speed, in: 0.1...4.0, step: 0.1, label: "Speed", valueFormatter: { String(format: "%.1fx", $0) })
                            DomChatSlider(value: $draft.pitch, in: 0.1...2.0, step: 0.1, label: "Pitch", valueFormatter: { String(format: "%.1fx", $0) })
                        }
                        .padding(14)
                    }
                }
                .padding(16)
            }
            .domChatFadeEdges(topHeight: 16, bottomHeight: 48)

            HStack(spacing: 12) {
                Button("Cancel", action: onCancel)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Color.white.opacity(0.10), in: Capsule())
                    .foregroundStyle(.white)
                    .buttonStyle(.plain)
                Button("Save") { onSave(draft) }
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                    .foregroundStyle(.white)
                    .fontWeight(.bold)
                    .buttonStyle(.plain)
            }
            .padding(16)
        }
        .background(Color.black.ignoresSafeArea())
        .domChatKeyboardDoneToolbar()
    }

    private func vField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.65))
            TextField(label, text: text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .padding(10)
                .foregroundStyle(.white)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

// MARK: - 6. About DomChat (`SettingAboutPage`, Version Update Hero Card, Spec §8.10)

public struct AboutSettingsView: View {
    private let settingsStore: any SettingsStoring
    private let onReplayOnboarding: () -> Void
    @State private var isCheckingUpdate = false
    @State private var statusText = "Up to Date"

    public init(settingsStore: any SettingsStoring, onReplayOnboarding: @escaping () -> Void) {
        self.settingsStore = settingsStore
        self.onReplayOnboarding = onReplayOnboarding
    }

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @State private var latestVersionText: String? = nil

    public var body: some View {
        let dark = colorScheme == .dark
        let appVer = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.1.1"
        let appBuild = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "48"
        let hasUpdate = statusText.contains("Available")

        DomChatOneUIScaffold(title: "About") {
            VStack(spacing: 16) {
                // Hero: bare 240pt logo + v1.1.1 specular pill (long-press forces check)
                VStack(spacing: 8) {
                    Image("AboutLogo", bundle: .main)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 240, height: 240)
                    Text("DomChat")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(palette.onSurface)
                    Text("v\(appVer)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(palette.onSurface.opacity(0.85))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(dark ? Color.black : palette.surfaceContainerHigh, in: Capsule())
                        .overlay(
                            Capsule().strokeBorder(
                                dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder,
                                lineWidth: 0.5
                            )
                        )
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
                .onLongPressGesture {
                    Task { await checkUpdates() }
                }

                // "Project" Section (matches SettingAboutPage.kt 1:1)
                DomChatSettingsGroup(title: "Project", cornerRadius: 16) {
                    if let repoURL = URL(string: "https://github.com/DomcordFr/Domchat") {
                        Link(destination: repoURL) {
                            DomChatSettingItem(
                                icon: "chevron.left.forwardslash.chevron.right",
                                iconColor: .white,
                                title: "Source Code",
                                subtitle: "github.com/DomcordFr/Domchat",
                                showDivider: false
                            ) {
                                Image(systemName: "arrow.up.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(palette.onSurfaceVariant)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    DomChatSettingItem(
                        icon: "shield.fill",
                        iconColor: .white,
                        title: "JanitorAI Hub & Backend",
                        subtitle: "Allow DomChat to connect to our backend for JanitorAI Hub and creator lookups.",
                        showDivider: false
                    ) {
                        DomChatGlassSwitch(isOn: Binding(
                            get: { settingsStore.displaySetting.enableJanitorHub },
                            set: { v in settingsStore.updateDisplaySetting { $0.enableJanitorHub = v } }
                        ))
                    }
                    DomChatSettingItem(
                        icon: "arrow.clockwise",
                        iconColor: .white,
                        title: "Check for Updates",
                        subtitle: "Automatically check GitHub Releases for new DomChat versions on launch.",
                        showDivider: false
                    ) {
                        DomChatGlassSwitch(isOn: Binding(
                            get: { settingsStore.displaySetting.autoCheckUpdates },
                            set: { v in settingsStore.updateDisplaySetting { $0.autoCheckUpdates = v } }
                        ))
                    }
                }

                // Version Update Hero Card (matches SettingAboutPage.kt:215-330)
                DomChatSettingsGroup(cornerRadius: 16) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            HStack(spacing: 14) {
                                Image(systemName: "arrow.down.circle")
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundStyle(palette.onSurface)
                                    .frame(width: 24, height: 24)
                                Text("Version Update")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundStyle(palette.onSurface)
                            }
                            Spacer()
                            Text(isCheckingUpdate ? "Checking..." : statusText)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(hasUpdate ? Color(rgbHex: 0x34C759) : palette.onSurface.opacity(0.70))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3)
                                .background(dark ? Color.black : palette.surfaceContainerHigh, in: Capsule())
                                .overlay(
                                    Capsule().strokeBorder(
                                        hasUpdate
                                            ? AnyShapeStyle(Color(rgbHex: 0x34C759).opacity(0.45))
                                            : AnyShapeStyle(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder),
                                        lineWidth: 0.5
                                    )
                                )
                        }

                        HStack(spacing: 10) {
                            metricTile("INSTALLED", "v\(appVer)")
                            metricTile("LATEST RELEASE", latestVersionText.map { "v\($0)" } ?? "v\(appVer)")
                        }

                        Button {
                            Task { await checkUpdates() }
                        } label: {
                            HStack(spacing: 8) {
                                if isCheckingUpdate {
                                    ProgressView().controlSize(.small).tint(palette.onSurface)
                                } else {
                                    Image(systemName: "arrow.down.to.line")
                                        .font(.system(size: 15, weight: .semibold))
                                }
                                Text(isCheckingUpdate ? "Checking..." : (hasUpdate ? "Install Latest" : "Check for Updates"))
                                    .font(.system(size: 15, weight: .semibold))
                            }
                            .foregroundStyle(palette.onSurface)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(dark ? Color.black : palette.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(
                                    dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder,
                                    lineWidth: 0.5
                                )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                }

                // System Information (3 separate rows matching SettingAboutPage.kt)
                DomChatSettingsGroup(title: "System Information", cornerRadius: 16) {
                    DomChatSettingItem(icon: "iphone", iconColor: .white, title: "iOS Version", subtitle: "iOS \(UIDevice.current.systemVersion) (build \(appBuild))", showDivider: false)
                    DomChatSettingItem(icon: "ipad.and.iphone", iconColor: .white, title: "Device", subtitle: UIDevice.current.model, showDivider: false)
                    DomChatSettingItem(icon: "cpu", iconColor: .white, title: "Architecture", subtitle: currentArchitecture(), showDivider: false)
                }

                DomChatSettingsGroup(cornerRadius: 16) {
                    DomChatSettingItem(
                        icon: "sparkles",
                        iconColor: .white,
                        title: "Replay Welcome Onboarding",
                        subtitle: "Walk through provider & starter setup again",
                        showDivider: false,
                        action: onReplayOnboarding
                    ) {
                        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(palette.onSurfaceVariant)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func currentArchitecture() -> String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64 (Simulator)"
        #else
        return "Unknown"
        #endif
    }

    private func metricTile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .center, spacing: 3) {
            Text(label)
                .font(.system(size: 11, weight: .bold))
                .tracking(0.5)
                .foregroundStyle(palette.onSurfaceVariant)
            Text(value)
                .font(.system(size: 16, weight: .heavy).monospacedDigit())
                .foregroundStyle(palette.onSurface)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .background(palette.isDark ? Color.black : palette.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(palette.isDark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.5))
    }

    private func checkUpdates() async {
        isCheckingUpdate = true
        defer { isCheckingUpdate = false }
        let current = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.1.1"
        guard let url = URL(string: "https://api.github.com/repos/DomcordFr/Domchat/releases/latest") else {
            statusText = "Check Failed"
            return
        }
        do {
            var req = URLRequest(url: url)
            req.timeoutInterval = 10
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = (obj["tag_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) else {
                statusText = "Unavailable"
                DomChatToastCenter.shared.show("Could not verify latest release", style: .warning)
                return
            }
            let normalized = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
            latestVersionText = normalized
            if normalized.compare(current, options: .numeric) == .orderedDescending {
                statusText = "Update Available"
                DomChatToastCenter.shared.show("DomChat \(normalized) is available", style: .info)
            } else {
                statusText = "Up to Date"
                DomChatToastCenter.shared.show("DomChat \(current) is up to date", style: .success)
            }
        } catch {
            statusText = "Offline"
            DomChatToastCenter.shared.show("Update check failed: \(error.localizedDescription)", style: .warning)
        }
    }
}
