import SwiftUI
import UIKit
import DomChatContracts

// MARK: - 1. Global Keyboard Contract & Swipe-Back Gesture Restorer

@MainActor
public enum DomChatKeyboard {
    public static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

/// Restores UIKit's native `interactivePopGestureRecognizer` when SwiftUI hides the navigation bar
/// with `.toolbar(.hidden, for: .navigationBar)` so all 29+ pushed screens support edge swipe-back.
private struct InteractivePopGestureEnabler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> PopGestureVC {
        PopGestureVC()
    }

    func updateUIViewController(_ uiViewController: PopGestureVC, context: Context) {
        uiViewController.enablePopGesture()
    }

    final class PopGestureVC: UIViewController, UIGestureRecognizerDelegate {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            enablePopGesture()
        }

        func enablePopGesture() {
            guard let nav = navigationController else { return }
            nav.interactivePopGestureRecognizer?.isEnabled = true
            nav.interactivePopGestureRecognizer?.delegate = self
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let nav = navigationController else { return false }
            return nav.viewControllers.count > 1
        }
    }
}

public struct DomChatKeyboardDoneModifier: ViewModifier {
    private let onDone: (() -> Void)?
    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme

    public init(onDone: (() -> Void)? = nil) {
        self.onDone = onDone
    }

    public func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button {
                        DomChatKeyboard.dismiss()
                        onDone?()
                    } label: {
                        Text("Done")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.onSurface)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(
                                Capsule()
                                    .fill(colorScheme == .dark ? Color.black.opacity(0.86) : palette.surfaceContainer)
                                    .overlay(
                                        Capsule().strokeBorder(
                                            colorScheme == .dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder,
                                            lineWidth: 0.6
                                        )
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
    }
}

// MARK: - 2. Edge Fades, Blurs & sRGB-Linearized Luminance Helpers

public extension Color {
    var relativeLuminance: Double {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard ui.getRed(&r, green: &g, blue: &b, alpha: &a) else { return 0.5 }
        func linearize(_ c: CGFloat) -> Double {
            let v = Double(max(0, min(1, c)))
            return v <= 0.04045 ? (v / 12.92) : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
    }
}

public struct DomChatOpticalFadeChin: View {
    private let height: CGFloat
    private let color: Color?

    @Environment(\.domChatPalette) private var palette

    public init(height: CGFloat = 56, color: Color? = nil) {
        self.height = height
        self.color = color
    }

    public var body: some View {
        let base = color ?? palette.background
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0.0),
                .init(color: base.opacity(0.30), location: 0.30),
                .init(color: base.opacity(0.75), location: 0.65),
                .init(color: base, location: 1.0),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: height)
        .allowsHitTesting(false)
    }
}

public struct DomChatFadeEdgesModifier: ViewModifier {
    private let topHeight: CGFloat
    private let bottomHeight: CGFloat
    private let topVisible: Bool
    private let bottomVisible: Bool

    public init(topHeight: CGFloat = 44, bottomHeight: CGFloat = 64, topVisible: Bool = true, bottomVisible: Bool = true) {
        self.topHeight = topHeight
        self.bottomHeight = bottomHeight
        self.topVisible = topVisible
        self.bottomVisible = bottomVisible
    }

    public func body(content: Content) -> some View {
        content
            .mask {
                VStack(spacing: 0) {
                    if topVisible && topHeight > 0 {
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black.opacity(0.35), location: 0.30),
                                .init(color: .black.opacity(0.78), location: 0.65),
                                .init(color: .black, location: 1.0),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: topHeight)
                    }
                    Color.black
                    if bottomVisible && bottomHeight > 0 {
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0.0),
                                .init(color: .black.opacity(0.78), location: 0.35),
                                .init(color: .black.opacity(0.35), location: 0.70),
                                .init(color: .clear, location: 1.0),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: bottomHeight)
                    }
                }
            }
    }
}

public extension View {
    func domChatKeyboardDoneToolbar(onDone: (() -> Void)? = nil) -> some View {
        modifier(DomChatKeyboardDoneModifier(onDone: onDone))
    }

    func domChatFadeEdges(topHeight: CGFloat = 44, bottomHeight: CGFloat = 64, topVisible: Bool = true, bottomVisible: Bool = true) -> some View {
        modifier(DomChatFadeEdgesModifier(topHeight: topHeight, bottomHeight: bottomHeight, topVisible: topVisible, bottomVisible: bottomVisible))
    }

    func domChatHorizontalFadeEdges(width: CGFloat = 40) -> some View {
        mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: width)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: width)
            }
        }
    }
}

// MARK: - 3. OneUITopAppBar Collapsible Scaffold (Light/Dark + Safe-Area Bleed + Swipe-Back)

public struct DomChatOneUIScaffold<Content: View, Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let bottomChinHeight: CGFloat
    private let showBackButton: Bool
    private let trailing: () -> Trailing
    private let content: () -> Content

    @Environment(\.dismiss) private var dismiss
    @Environment(\.domChatPalette) private var palette
    @Environment(\.domChatHapticsEnabled) private var hapticsEnabled
    @Environment(\.domChatAnimationSpeed) private var animSpeed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scrollOffset: CGFloat = 0
    @State private var backPressed = false

    private let maxCollapseDistance: CGFloat = 110

    public init(
        title: String,
        subtitle: String? = nil,
        bottomChinHeight: CGFloat = 56,
        showBackButton: Bool = true,
        @ViewBuilder trailing: @escaping () -> Trailing,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.bottomChinHeight = bottomChinHeight
        self.showBackButton = showBackButton
        self.trailing = trailing
        self.content = content
    }
}

public extension DomChatOneUIScaffold where Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        bottomChinHeight: CGFloat = 56,
        showBackButton: Bool = true,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            bottomChinHeight: bottomChinHeight,
            showBackButton: showBackButton,
            trailing: { EmptyView() },
            content: content
        )
    }
}

extension DomChatOneUIScaffold {
    private var collapseProgress: Double {
        max(0, min(1, Double(scrollOffset / maxCollapseDistance)))
    }

    private var expandedAlpha: Double {
        max(0, min(1, 1.0 - (collapseProgress / 0.50)))
    }

    private var collapsedAlpha: Double {
        max(0, min(1, (collapseProgress - 0.80) / 0.20))
    }

    public var body: some View {
        ZStack(alignment: .top) {
            palette.background.ignoresSafeArea()

            // Hidden UIKit bridge restoring native interactivePopGestureRecognizer
            InteractivePopGestureEnabler()
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)

            ScrollView {
                VStack(spacing: 0) {
                    // Expanded Hero Header (30% screen height, 32pt Bold centered matching OneUITopAppBar.kt)
                    VStack(spacing: 4) {
                        Text(title)
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(palette.onSurface)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.caption)
                                .foregroundStyle(palette.onSurfaceVariant)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: max(144, min(220, UIScreen.main.bounds.height * 0.24)), alignment: .center)
                    .padding(.top, 56)
                    .padding(.horizontal, 24)
                    .opacity(expandedAlpha)
                    .offset(y: -CGFloat(collapseProgress) * 18)

                    content()
                        .padding(.bottom, max(28, bottomChinHeight))
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: CGFloat.self) { geo in
                max(0, geo.contentOffset.y + geo.contentInsets.top)
            } action: { _, newOffset in
                scrollOffset = newOffset
            }

            // Fixed Collapsed Chrome Bar + 64pt Overlapping Bottom Fade (extends into top safe area!)
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    if showBackButton {
                        Button {
                            DomChatKeyboard.dismiss()
                            if hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.72)
                            }
                            dismiss()
                        } label: {
                            Image(systemName: "arrow.left")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(palette.onSurface)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                                .scaleEffect(backPressed ? DomChatMotion.pressScaleFactor : 1.0)
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { _ in
                                    withAnimation(DomChatMotion.pressSpring(speed: animSpeed, reduceMotion: reduceMotion)) {
                                        backPressed = true
                                    }
                                }
                                .onEnded { _ in
                                    withAnimation(DomChatMotion.pressSpring(speed: animSpeed, reduceMotion: reduceMotion)) {
                                        backPressed = false
                                    }
                                }
                        )
                    }

                    Text(title)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(palette.onSurface)
                        .lineLimit(1)
                        .opacity(collapsedAlpha)

                    Spacer(minLength: 8)
                    trailing()
                }
                .frame(height: 56)
                .padding(.horizontal, 12)
                .background((palette.isDark ? Color.black : palette.background).ignoresSafeArea(edges: .top))

                // 64pt overlapping bottom fade from OneUITopAppBar
                LinearGradient(
                    stops: [
                        .init(color: (palette.isDark ? Color.black : palette.background).opacity(collapseProgress > 0.02 ? 0.96 : 0.16), location: 0.0),
                        .init(color: (palette.isDark ? Color.black : palette.background).opacity(collapseProgress > 0.30 ? 0.65 : 0.08), location: 0.42),
                        .init(color: .clear, location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 64)
                .allowsHitTesting(false)
            }

            // Bottom Optical Fade Chin
            if bottomChinHeight > 0 {
                VStack {
                    Spacer()
                    DomChatOpticalFadeChin(height: bottomChinHeight, color: palette.background)
                }
                .ignoresSafeArea(edges: .bottom)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - 4. DomChatSettingsGroup & Item (Light/Dark + Motion)

public struct DomChatSettingsGroup<Content: View>: View {
    private let title: String?
    private let cornerRadius: CGFloat
    private let content: Content

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme

    public init(title: String? = nil, cornerRadius: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.title = title
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    public var body: some View {
        let dark = colorScheme == .dark
        VStack(alignment: .leading, spacing: 6) {
            if let title, !title.isEmpty {
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(palette.onSurface.opacity(0.88))
                    .padding(.leading, 18)
            }

            VStack(spacing: 0) {
                content
            }
            .padding(.vertical, 4)
            .background(
                dark ? Color.black : palette.surface,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder,
                        lineWidth: 0.5
                    )
            )
        }
    }
}

public struct DomChatSettingItem<Trailing: View>: View {
    private let icon: String?
    private let svgSlug: String?
    private let iconColor: Color?
    private let title: String
    private let subtitle: String?
    private let showDivider: Bool
    private let action: (() -> Void)?
    private let trailing: () -> Trailing

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.domChatAnimationSpeed) private var animSpeed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPressed = false

    public init(
        icon: String? = nil,
        svgSlug: String? = nil,
        iconColor: Color? = nil,
        title: String,
        subtitle: String? = nil,
        showDivider: Bool = true,
        action: (() -> Void)? = nil,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.icon = icon
        self.svgSlug = svgSlug
        self.iconColor = iconColor
        self.title = title
        self.subtitle = subtitle
        self.showDivider = showDivider
        self.action = action
        self.trailing = trailing
    }
}

public extension DomChatSettingItem where Trailing == EmptyView {
    init(
        icon: String? = nil,
        svgSlug: String? = nil,
        iconColor: Color? = nil,
        title: String,
        subtitle: String? = nil,
        showDivider: Bool = true,
        action: (() -> Void)? = nil
    ) {
        self.init(
            icon: icon,
            svgSlug: svgSlug,
            iconColor: iconColor,
            title: title,
            subtitle: subtitle,
            showDivider: showDivider,
            action: action,
            trailing: { EmptyView() }
        )
    }
}

extension DomChatSettingItem {
    public var body: some View {
        let dark = colorScheme == .dark
        let resolvedIconColor: Color = {
            if let iconColor {
                // Avoid invisible pure white icons in Light Mode
                if !dark && iconColor.relativeLuminance > 0.90 {
                    return palette.onSurface
                }
                return iconColor
            }
            return palette.onSurface
        }()

        return VStack(spacing: 0) {
            let rowContent = HStack(spacing: 14) {
                if let svgSlug {
                    DomChatSvgIconView(slug: svgSlug, size: 22, color: resolvedIconColor)
                        .frame(width: 24, height: 24)
                } else if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(resolvedIconColor)
                        .frame(width: 24, height: 24)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(palette.onSurface)
                        .multilineTextAlignment(.leading)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(palette.onSurfaceVariant)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }

                Spacer(minLength: 8)
                trailing()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background {
                if isPressed {
                    RadialGradient(
                        colors: [(dark ? Color.white : Color.black).opacity(0.09), .clear],
                        center: .center,
                        startRadius: 4,
                        endRadius: 180
                    )
                }
            }
            .scaleEffect(isPressed ? DomChatMotion.pressScaleFactor : 1.0)
            .contentShape(Rectangle())

            if let action {
                Button {
                    DomChatKeyboard.dismiss()
                    action()
                } label: {
                    rowContent
                }
                .buttonStyle(.plain)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            if !isPressed {
                                withAnimation(DomChatMotion.pressSpring(speed: animSpeed, reduceMotion: reduceMotion)) {
                                    isPressed = true
                                }
                            }
                        }
                        .onEnded { _ in
                            withAnimation(DomChatMotion.pressSpring(speed: animSpeed, reduceMotion: reduceMotion)) {
                                isPressed = false
                            }
                        }
                )
            } else {
                rowContent
            }

            if showDivider {
                Rectangle()
                    .fill(palette.outlineVariant.opacity(dark ? 0.45 : 0.70))
                    .frame(height: 0.5)
                    .padding(.horizontal, 16)
            }
        }
    }
}

// MARK: - 5. DomChatGlassSwitch (56x28pt Pill Track, Thumb Border, Recoil & Haptic)

public struct DomChatGlassSwitch: View {
    @Binding private var isOn: Bool
    private let accent: Color?
    private let disabled: Bool
    private let onToggle: ((Bool) -> Void)?

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.domChatHapticsEnabled) private var hapticsEnabled
    @Environment(\.domChatAnimationSpeed) private var animSpeed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stretching = false

    public init(
        isOn: Binding<Bool>,
        accent: Color? = nil,
        disabled: Bool = false,
        onToggle: ((Bool) -> Void)? = nil
    ) {
        self._isOn = isOn
        self.accent = accent
        self.disabled = disabled
        self.onToggle = onToggle
    }

    private var activeTrackColor: Color {
        let base = accent ?? palette.primary
        return base.relativeLuminance > 0.82 ? Color(rgbHex: 0x34C759) : base
    }

    public var body: some View {
        let dark = colorScheme == .dark
        Button {
            guard !disabled else { return }
            DomChatKeyboard.dismiss()
            if hapticsEnabled {
                UISelectionFeedbackGenerator().selectionChanged()
            }
            stretching = true
            withAnimation(DomChatMotion.spring(response: 0.26, dampingFraction: 0.55, speed: animSpeed, reduceMotion: reduceMotion)) {
                isOn.toggle()
            }
            onToggle?(isOn)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(160))
                withAnimation(.easeOut(duration: 0.12)) {
                    stretching = false
                }
            }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? activeTrackColor : (dark ? Color.white.opacity(0.16) : Color.black.opacity(0.14)))
                    .overlay(
                        Capsule().strokeBorder(
                            dark ? Color.white.opacity(0.14) : Color.black.opacity(0.12),
                            lineWidth: 0.5
                        )
                    )
                    .frame(width: 56, height: 28)

                Capsule()
                    .fill(.white)
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.60), lineWidth: 0.6))
                    .frame(width: stretching ? 36 : 30, height: stretching ? 19 : 22)
                    .shadow(color: .black.opacity(dark ? 0.30 : 0.18), radius: 2, y: 1)
                    .padding(.horizontal, 3)
            }
            .opacity(disabled ? 0.38 : 1.0)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .local)
                .onChanged { value in
                    guard !disabled else { return }
                    if abs(value.translation.width) > abs(value.translation.height) {
                        stretching = true
                    }
                }
                .onEnded { value in
                    guard !disabled else { return }
                    let targetOn = value.translation.width > 10 ? true : (value.translation.width < -10 ? false : isOn)
                    if targetOn != isOn {
                        DomChatKeyboard.dismiss()
                        if hapticsEnabled { UISelectionFeedbackGenerator().selectionChanged() }
                        withAnimation(DomChatMotion.spring(response: 0.26, dampingFraction: 0.48, speed: animSpeed, reduceMotion: reduceMotion)) {
                            isOn = targetOn
                        }
                        onToggle?(targetOn)
                    }
                    withAnimation(.easeOut(duration: 0.12)) { stretching = false }
                }
        )
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

// MARK: - 6. LiquidGlassSegmentedTabs

public struct DomChatSegmentedTabs<Tab: Hashable & Identifiable>: View {
    private let tabs: [Tab]
    @Binding private var selection: Tab
    private let height: CGFloat
    private let label: (Tab) -> String
    private let badge: ((Tab) -> String?)?

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.domChatHapticsEnabled) private var hapticsEnabled
    @Environment(\.domChatAnimationSpeed) private var animSpeed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var namespace

    public init(
        tabs: [Tab],
        selection: Binding<Tab>,
        height: CGFloat = 40,
        label: @escaping (Tab) -> String,
        badge: ((Tab) -> String?)? = nil
    ) {
        self.tabs = tabs
        self._selection = selection
        self.height = height
        self.label = label
        self.badge = badge
    }

    public var body: some View {
        let dark = colorScheme == .dark
        HStack(spacing: 4) {
            ForEach(tabs) { tab in
                let isSelected = tab == selection
                Button {
                    DomChatKeyboard.dismiss()
                    if tab != selection && hapticsEnabled {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.65)
                    }
                    withAnimation(DomChatMotion.spring(response: 0.42, dampingFraction: 0.86, speed: animSpeed, reduceMotion: reduceMotion)) {
                        selection = tab
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(label(tab))
                            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? palette.onSurface : palette.onSurfaceVariant)
                            .lineLimit(1)
                        if let b = badge?(tab), !b.isEmpty {
                            Text(b)
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .foregroundStyle(palette.onSurfaceVariant)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(dark ? Color.white.opacity(0.14) : palette.surface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(
                                            dark ? DomChatTokens.specularBorderGradient : DomChatTokens.lightSpecularBorder,
                                            lineWidth: 0.85
                                        )
                                )
                                .matchedGeometryEffect(id: "seg-thumb", in: namespace)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .frame(height: height)
        .background(
            dark ? Color.black : palette.surfaceContainerHighest.opacity(0.75),
            in: RoundedRectangle(cornerRadius: 15, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.5)
        )
    }
}

// MARK: - 7. DomChatSheetHeader & Drag Handle

public struct DomChatSheetDragHandle: View {
    @Environment(\.colorScheme) private var colorScheme
    public init() {}
    public var body: some View {
        Capsule()
            .fill(colorScheme == .dark ? Color.white.opacity(0.32) : Color.black.opacity(0.22))
            .frame(width: 38, height: 4.5)
            .padding(.top, 8)
            .padding(.bottom, 6)
    }
}

public struct DomChatSheetHeader<Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let badge: String?
    private let onClose: () -> Void
    private let trailing: () -> Trailing

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.domChatHapticsEnabled) private var hapticsEnabled

    public init(
        title: String,
        subtitle: String? = nil,
        badge: String? = nil,
        onClose: @escaping () -> Void,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.badge = badge
        self.onClose = onClose
        self.trailing = trailing
    }
}

public extension DomChatSheetHeader where Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        badge: String? = nil,
        onClose: @escaping () -> Void
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            badge: badge,
            onClose: onClose,
            trailing: { EmptyView() }
        )
    }
}

extension DomChatSheetHeader {
    public var body: some View {
        let dark = colorScheme == .dark
        return VStack(spacing: 0) {
            DomChatSheetDragHandle()

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(palette.onSurface)
                        if let badge, !badge.isEmpty {
                            Text(badge)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(palette.onSurface)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(dark ? Color.black : palette.surfaceContainerHigh, in: Capsule())
                                .overlay(Capsule().strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.5))
                        }
                    }
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.onSurfaceVariant)
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 8)
                trailing()

                Button {
                    DomChatKeyboard.dismiss()
                    if hapticsEnabled {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.65)
                    }
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.onSurface.opacity(0.85))
                        .frame(width: 32, height: 32)
                        .background(
                            Circle()
                                .fill(dark ? Color.black : palette.surfaceContainerHigh)
                                .overlay(
                                    Circle().strokeBorder(
                                        dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder,
                                        lineWidth: 0.5
                                    )
                                )
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)

            Rectangle()
                .fill(palette.outlineVariant.opacity(0.6))
                .frame(height: 0.5)
        }
        .background(palette.background)
    }
}

// MARK: - 8. Dynamic Island AppToast (Queue of 4, 6s Default, Action Button, Light/Dark)

public enum DomChatToastStyle: Sendable {
    case normal
    case success
    case info
    case warning
    case error
    case restart

    var accentColor: Color {
        switch self {
        case .normal: Color(rgbHex: 0xF2F2F7)
        case .success: Color(rgbHex: 0x34D399)
        case .info: Color(rgbHex: 0x93C5FD)
        case .warning: Color(rgbHex: 0xFFD479)
        case .error: Color(rgbHex: 0xFF6B6B)
        case .restart: Color(rgbHex: 0x34C759)
        }
    }

    var systemIcon: String? {
        switch self {
        case .normal: nil
        case .success: "checkmark.circle.fill"
        case .info: "info.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        case .restart: "arrow.clockwise.circle.fill"
        }
    }
}

public struct DomChatToastMessage: Identifiable, Sendable {
    public let id: UUID
    public let message: String
    public let style: DomChatToastStyle
    public let actionLabel: String?
    public let action: (@MainActor () -> Void)?

    public init(
        id: UUID = UUID(),
        message: String,
        style: DomChatToastStyle = .normal,
        actionLabel: String? = nil,
        action: (@MainActor () -> Void)? = nil
    ) {
        self.id = id
        self.message = message
        self.style = style
        self.actionLabel = actionLabel
        self.action = action
    }
}

@MainActor
@Observable
public final class DomChatToastCenter {
    public static let shared = DomChatToastCenter()
    /// Up to 4 simultaneous stacked toasts matching Android `AppToast.kt`
    public var activeToasts: [DomChatToastMessage] = []
    public var currentToast: DomChatToastMessage? { activeToasts.last }
    private var dismissTasks: [UUID: Task<Void, Never>] = [:]

    private init() {}

    public func show(
        _ message: String,
        style: DomChatToastStyle = .normal,
        duration: Duration = .seconds(5.0),
        actionLabel: String? = nil,
        action: (@MainActor () -> Void)? = nil
    ) {
        let item = DomChatToastMessage(message: message, style: style, actionLabel: actionLabel, action: action)
        withAnimation(.spring(response: 0.34, dampingFraction: 0.76)) {
            if activeToasts.count >= 4 {
                if let oldest = activeToasts.first {
                    dismissTasks[oldest.id]?.cancel()
                    dismissTasks.removeValue(forKey: oldest.id)
                }
                activeToasts.removeFirst()
            }
            activeToasts.append(item)
        }
        dismissTasks[item.id] = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.dismiss(id: item.id)
        }
    }

    public func dismiss(id: UUID? = nil) {
        let targetId = id ?? activeToasts.last?.id
        guard let targetId else { return }
        dismissTasks[targetId]?.cancel()
        dismissTasks.removeValue(forKey: targetId)
        withAnimation(.easeOut(duration: 0.20)) {
            activeToasts.removeAll { $0.id == targetId }
        }
    }
}

public struct DomChatToastOverlay: View {
    @State private var dragOffsets: [UUID: CGFloat] = [:]
    @State private var expandedIds: Set<UUID> = []
    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.domChatHapticsEnabled) private var hapticsEnabled

    public init() {}

    public var body: some View {
        let center = DomChatToastCenter.shared
        let dark = colorScheme == .dark
        VStack(spacing: 8) {
            ForEach(center.activeToasts) { toast in
                toastCard(toast, dark: dark, center: center)
            }
            Spacer()
        }
        .padding(.top, 8)
        .allowsHitTesting(!center.activeToasts.isEmpty)
    }

    private func toastCard(_ toast: DomChatToastMessage, dark: Bool, center: DomChatToastCenter) -> some View {
        let isLong = toast.message.count > 80
        let isExpanded = expandedIds.contains(toast.id)
        let offsetX = dragOffsets[toast.id] ?? 0
        let strokeStyle: AnyShapeStyle = toast.style == .normal
            ? AnyShapeStyle(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder)
            : AnyShapeStyle(toast.style.accentColor.opacity(0.45))
        let fillColor: Color = dark ? Color.black : palette.surface.opacity(0.96)
        let borderShape = RoundedRectangle(cornerRadius: 20, style: .continuous)

        return HStack(spacing: 10) {
            if let icon = toast.style.systemIcon {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(toast.style.accentColor)
            }

            Text(toast.message)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(dark ? .white : palette.onSurface)
                .lineLimit(isExpanded || !isLong ? 6 : 2)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 0)

            if let actionLabel = toast.actionLabel, let action = toast.action {
                Button(actionLabel) {
                    action()
                    center.dismiss(id: toast.id)
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(toast.style == .normal ? palette.primary : toast.style.accentColor)
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            borderShape
                .fill(fillColor)
                .overlay(borderShape.strokeBorder(strokeStyle, lineWidth: 0.8))
        )
        .clipShape(borderShape)
        .specularSweepOnTrigger(toast.id, tint: .white, peakAlpha: 0.16, duration: 0.72)
        .shadow(color: .black.opacity(dark ? 0.55 : 0.16), radius: 14, y: 6)
        .padding(.horizontal, 18)
        .offset(x: offsetX)
        .onTapGesture {
            if isLong {
                withAnimation(.easeOut(duration: 0.18)) {
                    if isExpanded { expandedIds.remove(toast.id) } else { expandedIds.insert(toast.id) }
                }
            }
        }
        .gesture(
            DragGesture(minimumDistance: 10)
                .onChanged { value in
                    dragOffsets[toast.id] = value.translation.width
                }
                .onEnded { value in
                    if abs(value.translation.width) > 80 {
                        if hapticsEnabled {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6)
                        }
                        center.dismiss(id: toast.id)
                        dragOffsets.removeValue(forKey: toast.id)
                    } else {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            dragOffsets[toast.id] = 0
                        }
                    }
                }
        )
        .onDisappear {
            dragOffsets.removeValue(forKey: toast.id)
            expandedIds.remove(toast.id)
        }
        .transition(.move(edge: .top).combined(with: .scale(scale: 0.78)).combined(with: .opacity))
    }
}

// MARK: - 9. Search Pill Bar (52pt Android Style, Light/Dark)

public struct DomChatSearchBar: View {
    @Binding private var text: String
    private let placeholder: String
    @FocusState private var isFocused: Bool
    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    private let onSubmit: (() -> Void)?

    public init(text: Binding<String>, placeholder: String = "Search...", onSubmit: (() -> Void)? = nil) {
        self._text = text
        self.placeholder = placeholder
        self.onSubmit = onSubmit
    }

    public var body: some View {
        let dark = colorScheme == .dark
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(palette.onSurfaceVariant)

            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(palette.onSurfaceVariant.opacity(0.7)))
                .focused($isFocused)
                .foregroundStyle(palette.onSurface)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .onSubmit {
                    DomChatKeyboard.dismiss()
                    onSubmit?()
                }

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(palette.onSurfaceVariant)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(dark ? Color.black : palette.surface, in: Capsule())
        .overlay(
            Capsule().strokeBorder(
                dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder,
                lineWidth: 0.5
            )
        )
    }
}

// MARK: - 10. Floating Destructive Confirmation Dialog (Android Parity)

public struct DomChatDestructiveConfirmDialog: View {
    private let title: String
    private let message: String
    private let confirmLabel: String
    private let cancelLabel: String
    private let onConfirm: () -> Void
    private let onCancel: () -> Void

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.domChatHapticsEnabled) private var hapticsEnabled

    public init(
        title: String,
        message: String,
        confirmLabel: String = "Delete",
        cancelLabel: String = "Cancel",
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.title = title
        self.message = message
        self.confirmLabel = confirmLabel
        self.cancelLabel = cancelLabel
        self.onConfirm = onConfirm
        self.onCancel = onCancel
    }

    public var body: some View {
        let dark = colorScheme == .dark
        ZStack {
            palette.scrim
                .ignoresSafeArea()
                .onTapGesture { onCancel() }

            VStack(alignment: .leading, spacing: 14) {
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(palette.onSurface)

                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(palette.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button {
                        onCancel()
                    } label: {
                        Text(cancelLabel)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.onSurface)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(palette.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        if hapticsEnabled {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.78)
                        }
                        onConfirm()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "trash.fill")
                                .font(.system(size: 13, weight: .semibold))
                            Text(confirmLabel)
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Color(rgbHex: 0xE53935), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
            }
            .padding(20)
            .background(
                dark ? Color.black : palette.surface,
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.7)
            )
            .shadow(color: .black.opacity(dark ? 0.65 : 0.22), radius: 22, y: 10)
            .padding(.horizontal, 28)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.94)))
    }
}

public extension View {
    func domChatDestructiveConfirm(
        isPresented: Binding<Bool>,
        title: String,
        message: String,
        confirmLabel: String = "Delete",
        onConfirm: @escaping () -> Void
    ) -> some View {
        overlay {
            if isPresented.wrappedValue {
                DomChatDestructiveConfirmDialog(
                    title: title,
                    message: message,
                    confirmLabel: confirmLabel,
                    onConfirm: {
                        isPresented.wrappedValue = false
                        onConfirm()
                    },
                    onCancel: {
                        isPresented.wrappedValue = false
                    }
                )
            }
        }
    }
}

// MARK: - 11. AutoSaveIndicator, EmptyStateCard, GlassCard & GlassButton (Phase 5B)

public struct DomChatAutoSaveIndicator: View {
    private let label: String
    private let isSaving: Bool

    public init(label: String = "Saved", isSaving: Bool = false) {
        self.label = label
        self.isSaving = isSaving
    }

    public var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(isSaving ? Color(rgbHex: 0xFFC857) : Color(rgbHex: 0x34D399))
                .frame(width: 6, height: 6)
            Text(isSaving ? "Saving…" : label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isSaving ? Color(rgbHex: 0xFFC857) : Color(rgbHex: 0x34D399))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background((isSaving ? Color(rgbHex: 0xFFC857) : Color(rgbHex: 0x34D399)).opacity(0.14), in: Capsule())
    }
}

public struct DomChatEmptyStateCard: View {
    private let icon: String
    private let title: String
    private let message: String
    private let actionTitle: String?
    private let action: (() -> Void)?

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme

    public init(
        icon: String,
        title: String,
        message: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.icon = icon
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        let dark = colorScheme == .dark
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(palette.onSurfaceVariant.opacity(0.70))
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(palette.onSurface)
            Text(message)
                .font(.caption)
                .foregroundStyle(palette.onSurfaceVariant)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.onPrimary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(palette.primary, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(dark ? Color.black : palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.5)
        )
    }
}

public struct DomChatGlassCard<Content: View>: View {
    private let cornerRadius: CGFloat
    private let display: DisplaySetting
    private let content: Content

    public init(
        cornerRadius: CGFloat = DomChatTokens.cardRadius,
        display: DisplaySetting = DisplaySetting(),
        @ViewBuilder content: () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.display = display
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .adaptiveGlassSurface(in: shape, kind: .uiChrome, display: display)
    }
}

public struct DomChatGlassButton: View {
    private let title: String
    private let icon: String?
    private let display: DisplaySetting
    private let action: () -> Void

    @Environment(\.domChatPalette) private var palette

    public init(
        _ title: String,
        icon: String? = nil,
        display: DisplaySetting = DisplaySetting(),
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.display = display
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon).font(.caption.weight(.bold))
                }
                Text(title).font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(palette.onSurface)
            .padding(.horizontal, 16)
            .frame(height: 42)
            .adaptiveGlassSurface(in: Capsule(), kind: .uiChrome, display: display, interactive: true)
        }
        .buttonStyle(.plain)
    }
}

public extension View {
    func domChatOledButtonStyle(emphasized: Bool = false, compact: Bool = true) -> some View {
        self
            .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
            .foregroundStyle(.white.opacity(emphasized ? 1.0 : 0.85))
            .padding(.horizontal, compact ? 14 : 18)
            .frame(minHeight: compact ? 36 : 44)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(
                    emphasized ? AnyShapeStyle(DomChatTokens.specularBorderGradient) : AnyShapeStyle(DomChatTokens.specularBorderSubtle),
                    lineWidth: emphasized ? 0.8 : 0.5
                )
            )
            .buttonStyle(.plain)
    }
}
