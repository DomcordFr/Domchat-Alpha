import SwiftUI
import DomChatContracts

/// Floating anchored popover card (`FloatingWindow.kt` / `AnchoredPopover`)
/// for context menus, `ContextUsagePopup`, `CharacterActionPopover`, and `UserMessageDropdown`.
public struct DomChatAnchoredPopover<Content: View>: View {
    @Binding private var isPresented: Bool
    private let alignment: Alignment
    private let width: CGFloat
    private let display: DisplaySetting
    private let topOffset: CGFloat
    private let content: () -> Content

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.domChatAnimationSpeed) private var animSpeed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        isPresented: Binding<Bool>,
        alignment: Alignment = .topTrailing,
        width: CGFloat = 310,
        topOffset: CGFloat = 62,
        display: DisplaySetting = DisplaySetting(),
        @ViewBuilder content: @escaping () -> Content
    ) {
        self._isPresented = isPresented
        self.alignment = alignment
        self.width = width
        self.topOffset = topOffset
        self.display = display
        self.content = content
    }

    public var body: some View {
        let dark = colorScheme == .dark
        let shape = RoundedRectangle(cornerRadius: DomChatTokens.cardRadius, style: .continuous)
        if isPresented {
            ZStack(alignment: alignment) {
                Color.black.opacity(dark ? 0.36 : 0.16)
                    .ignoresSafeArea()
                    .onTapGesture {
                        DomChatKeyboard.dismiss()
                        isPresented = false
                    }
                    .transition(.opacity)

                content()
                    .frame(maxWidth: width)
                    .padding(14)
                    .background {
                        Color.clear
                            .adaptiveGlassSurface(in: shape, kind: .uiChrome, display: display, subtleBorder: true)
                    }
                    .clipShape(shape)
                    .shadow(color: .black.opacity(dark ? 0.55 : 0.20), radius: 22, y: 8)
                    .padding(.horizontal, 14)
                    .padding(.top, topOffset)
                    .transition(.scale(scale: 0.90, anchor: alignment == .topTrailing ? .topTrailing : .top).combined(with: .opacity))
            }
            .animation(DomChatMotion.spring(response: 0.26, dampingFraction: 0.84, speed: animSpeed, reduceMotion: reduceMotion), value: isPresented)
        }
    }
}
