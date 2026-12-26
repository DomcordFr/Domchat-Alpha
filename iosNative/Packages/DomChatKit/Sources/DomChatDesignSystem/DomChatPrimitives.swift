import SwiftUI
import UIKit
import DomChatContracts

// MARK: - 1. Global Keyboard Contract

@MainActor
public enum DomChatKeyboard {
    public static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

public struct DomChatKeyboardDoneModifier: ViewModifier {
    private let onDone: (() -> Void)?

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
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(
                                Capsule()
                                    .fill(Color.black.opacity(0.86))
                                    .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
    }
}

// MARK: - 2. Edge Fades, Blurs & Luminance Helpers

public extension Color {
    var relativeLuminance: Double {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard ui.getRed(&r, green: &g, blue: &b, alpha: &a) else { return 0.5 }
        return 0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b)
    }
}

public struct DomChatOpticalFadeChin: View {
    private let height: CGFloat
    private let color: Color

    public init(height: CGFloat = 72, color: Color = .black) {
        self.height = height
        self.color = color
    }

    public var body: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0.0),
                .init(color: color.opacity(0.30), location: 0.30),
                .init(color: color.opacity(0.75), location: 0.65),
                .init(color: color, location: 1.0),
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

    public init(topHeight: CGFloat = 44, bottomHeight: CGFloat = 72, topVisible: Bool = true, bottomVisible: Bool = true) {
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

    func domChatFadeEdges(topHeight: CGFloat = 44, bottomHeight: CGFloat = 72, topVisible: Bool = true, bottomVisible: Bool = true) -> some View {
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

// MARK: - 3. OneUITopAppBar Collapsible Scaffold (Pure OLED #000000 + 64pt Overlap Fade)

public struct DomChatOneUIScaffold<Content: View, Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let bottomChinHeight: CGFloat
    private let showBackButton: Bool
    private let trailing: () -> Trailing
    private let content: () -> Content

    @Environment(\.dismiss) private var dismiss
    @State private var scrollOffset: CGFloat = 0

    private let maxCollapseDistance: CGFloat = 110

    public init(
        title: String,
        subtitle: String? = nil,
        bottomChinHeight: CGFloat = 72,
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
        bottomChinHeight: CGFloat = 72,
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
        max(0, min(1, (collapseProgress - 0.72) / 0.28))
    }

    public var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    // Expanded Hero Header (32pt Bold centered matching OneUITopAppBar)
                    VStack(spacing: 4) {
                        Text(title)
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.55))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 118, alignment: .center)
                    .padding(.top, 52)
                    .padding(.horizontal, 24)
                    .opacity(expandedAlpha)
                    .offset(y: -CGFloat(collapseProgress) * 14)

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

            // Fixed Collapsed Chrome Bar + 64pt Overlapping Bottom Fade + Progressive Blur
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    if showBackButton {
                        Button {
                            DomChatKeyboard.dismiss()
                            dismiss()
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(
                                    Circle()
                                        .fill(Color.black.opacity(0.75))
                                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    Text(title)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .opacity(collapsedAlpha)

                    Spacer(minLength: 8)
                    trailing()
                }
                .frame(height: 52)
                .padding(.horizontal, 16)
                .background(Color.black.opacity(0.92))

                // 64pt overlapping bottom fade from OneUITopAppBar
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.92), location: 0.0),
                        .init(color: .black.opacity(collapseProgress > 0.37 ? 0.68 : 0.25), location: 0.35),
                        .init(color: .clear, location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 36)
                .allowsHitTesting(false)
            }

            // Bottom Optical Fade Chin (52-104pt)
            if bottomChinHeight > 0 {
                VStack {
                    Spacer()
                    DomChatOpticalFadeChin(height: bottomChinHeight)
                }
                .ignoresSafeArea(edges: .bottom)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - 4. DomChatSettingsGroup & Item

public struct DomChatSettingsGroup<Content: View>: View {
    private let title: String?
    private let cornerRadius: CGFloat
    private let content: Content

    public init(title: String? = nil, cornerRadius: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.title = title
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title, !title.isEmpty {
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.90))
                    .padding(.leading, 18)
            }

            VStack(spacing: 0) {
                content
            }
            .padding(.vertical, 4)
            .background(Color.black, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.22), .white.opacity(0.05), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
                    )
            )
        }
    }
}

public struct DomChatSettingItem<Trailing: View>: View {
    private let icon: String?
    private let iconColor: Color
    private let title: String
    private let subtitle: String?
    private let showDivider: Bool
    private let action: (() -> Void)?
    private let trailing: () -> Trailing

    @State private var isPressed = false

    public init(
        icon: String? = nil,
        iconColor: Color = .white,
        title: String,
        subtitle: String? = nil,
        showDivider: Bool = true,
        action: (() -> Void)? = nil,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.icon = icon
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
        iconColor: Color = .white,
        title: String,
        subtitle: String? = nil,
        showDivider: Bool = true,
        action: (() -> Void)? = nil
    ) {
        self.init(
            icon: icon,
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
        VStack(spacing: 0) {
            let rowContent = HStack(spacing: 14) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(iconColor)
                        .frame(width: 24, height: 24)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.65))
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
                        colors: [.white.opacity(0.11), .clear],
                        center: .center,
                        startRadius: 4,
                        endRadius: 180
                    )
                }
            }
            .scaleEffect(isPressed ? 0.985 : 1.0)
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
                                withAnimation(.easeOut(duration: 0.11)) { isPressed = true }
                            }
                        }
                        .onEnded { _ in
                            withAnimation(.easeOut(duration: 0.24)) { isPressed = false }
                        }
                )
            } else {
                rowContent
            }

            if showDivider {
                Rectangle()
                    .fill(.white.opacity(0.08))
                    .frame(height: 0.5)
                    .padding(.horizontal, 16)
            }
        }
    }
}

// MARK: - 5. DomChatGlassSwitch (56x28pt Pill Track, 30x22pt Thumb, #34C759 Luminance Rule)

public struct DomChatGlassSwitch: View {
    @Binding private var isOn: Bool
    private let accent: Color
    private let disabled: Bool
    private let onToggle: ((Bool) -> Void)?

    @State private var stretching = false

    public init(
        isOn: Binding<Bool>,
        accent: Color = .white,
        disabled: Bool = false,
        onToggle: ((Bool) -> Void)? = nil
    ) {
        self._isOn = isOn
        self.accent = accent
        self.disabled = disabled
        self.onToggle = onToggle
    }

    private var activeTrackColor: Color {
        accent.relativeLuminance > 0.82 ? Color(rgbHex: 0x34C759) : accent
    }

    public var body: some View {
        Button {
            guard !disabled else { return }
            DomChatKeyboard.dismiss()
            stretching = true
            withAnimation(.spring(response: 0.26, dampingFraction: 0.52)) {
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
                    .fill(isOn ? activeTrackColor : Color.white.opacity(0.16))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
                    .frame(width: 56, height: 28)

                Capsule()
                    .fill(.white)
                    .frame(width: stretching ? 36 : 30, height: stretching ? 19 : 22)
                    .shadow(color: .black.opacity(0.28), radius: 2, y: 1)
                    .padding(.horizontal, 3)
            }
            .opacity(disabled ? 0.38 : 1.0)
        }
        .buttonStyle(.plain)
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
        HStack(spacing: 4) {
            ForEach(tabs) { tab in
                let isSelected = tab == selection
                Button {
                    DomChatKeyboard.dismiss()
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                        selection = tab
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(label(tab))
                            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? .white : .white.opacity(0.56))
                            .lineLimit(1)
                        if let b = badge?(tab), !b.isEmpty {
                            Text(b)
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .foregroundStyle(.white.opacity(0.72))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.white.opacity(0.14))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(DomChatTokens.specularBorderGradient, lineWidth: 0.85)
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
        .background(Color.black, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5)
        )
    }
}

// MARK: - 7. DomChatSheetHeader & Drag Handle

public struct DomChatSheetDragHandle: View {
    public init() {}
    public var body: some View {
        Capsule()
            .fill(Color.white.opacity(0.32))
            .frame(width: 38, height: 4.5)
            .padding(.top, 8)
            .padding(.bottom, 6)
    }
}

public struct DomChatSheetHeader<Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let onClose: () -> Void
    private let trailing: () -> Trailing

    public init(
        title: String,
        subtitle: String? = nil,
        onClose: @escaping () -> Void,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.onClose = onClose
        self.trailing = trailing
    }
}

public extension DomChatSheetHeader where Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        onClose: @escaping () -> Void
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            onClose: onClose,
            trailing: { EmptyView() }
        )
    }
}

extension DomChatSheetHeader {

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetDragHandle()

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 8)
                trailing()

                Button {
                    DomChatKeyboard.dismiss()
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 32, height: 32)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.08))
                                .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)

            Rectangle()
                .fill(.white.opacity(0.12))
                .frame(height: 0.5)
        }
        .background(Color.black)
    }
}

// MARK: - 8. Dynamic Island AppToast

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

    var systemIcon: String {
        switch self {
        case .normal: "sparkles"
        case .success: "checkmark.circle.fill"
        case .info: "info.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        case .restart: "arrow.clockwise.circle.fill"
        }
    }
}

public struct DomChatToastMessage: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let message: String
    public let style: DomChatToastStyle

    public init(id: UUID = UUID(), message: String, style: DomChatToastStyle = .normal) {
        self.id = id
        self.message = message
        self.style = style
    }
}

@MainActor
@Observable
public final class DomChatToastCenter {
    public static let shared = DomChatToastCenter()
    public var currentToast: DomChatToastMessage?
    private var dismissTask: Task<Void, Never>?

    private init() {}

    public func show(_ message: String, style: DomChatToastStyle = .normal, duration: Duration = .seconds(2.8)) {
        dismissTask?.cancel()
        withAnimation(.spring(response: 0.34, dampingFraction: 0.76)) {
            currentToast = DomChatToastMessage(message: message, style: style)
        }
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.22)) {
                self?.currentToast = nil
            }
        }
    }

    public func dismiss() {
        dismissTask?.cancel()
        withAnimation(.easeOut(duration: 0.18)) {
            currentToast = nil
        }
    }
}

public struct DomChatToastOverlay: View {
    @State private var dragOffsetX: CGFloat = 0

    public init() {}

    public var body: some View {
        let center = DomChatToastCenter.shared
        VStack {
            if let toast = center.currentToast {
                HStack(spacing: 10) {
                    Image(systemName: toast.style.systemIcon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(toast.style.accentColor)

                    Text(toast.message)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    Capsule()
                        .fill(Color.black.opacity(0.92))
                        .overlay(Capsule().strokeBorder(toast.style.accentColor.opacity(0.42), lineWidth: 0.8))
                )
                .shadow(color: .black.opacity(0.55), radius: 14, y: 6)
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .offset(x: dragOffsetX)
                .gesture(
                    DragGesture(minimumDistance: 10)
                        .onChanged { value in
                            dragOffsetX = value.translation.width
                        }
                        .onEnded { value in
                            if abs(value.translation.width) > 80 {
                                center.dismiss()
                                dragOffsetX = 0
                            } else {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                    dragOffsetX = 0
                                }
                            }
                        }
                )
                .onChange(of: toast.id) { _, _ in
                    dragOffsetX = 0
                }
                .onDisappear {
                    dragOffsetX = 0
                }
                .transition(.move(edge: .top).combined(with: .scale(scale: 0.78)).combined(with: .opacity))
            }
            Spacer()
        }
        .allowsHitTesting(center.currentToast != nil)
    }
}

// MARK: - 9. Search Pill Bar (Floating 48pt Android Style)

public struct DomChatSearchBar: View {
    @Binding private var text: String
    private let placeholder: String
    @FocusState private var isFocused: Bool
    private let onSubmit: (() -> Void)?

    public init(text: Binding<String>, placeholder: String = "Search...", onSubmit: (() -> Void)? = nil) {
        self._text = text
        self.placeholder = placeholder
        self.onSubmit = onSubmit
    }

    public var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white.opacity(0.58))

            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(.white.opacity(0.45)))
                .focused($isFocused)
                .foregroundStyle(.white)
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
                        .foregroundStyle(.white.opacity(0.55))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(Color.black, in: Capsule())
        .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
    }
}
