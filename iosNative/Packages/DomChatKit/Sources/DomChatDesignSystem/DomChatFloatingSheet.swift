import SwiftUI
import DomChatContracts

/// Translucent floating glass/OLED bottom sheet overlay (`DomChatInWindowBottomSheet`)
/// that keeps the live chat wallpaper visible and blurred underneath instead of opaque native `.sheet`.
public struct DomChatFloatingSheet<Content: View>: View {
    @Binding private var isPresented: Bool
    private let maxHeightFraction: CGFloat
    private let display: DisplaySetting
    private let content: () -> Content

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.domChatAnimationSpeed) private var animSpeed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragOffsetY: CGFloat = 0

    public init(
        isPresented: Binding<Bool>,
        maxHeightFraction: CGFloat = 0.86,
        display: DisplaySetting = DisplaySetting(),
        @ViewBuilder content: @escaping () -> Content
    ) {
        self._isPresented = isPresented
        self.maxHeightFraction = maxHeightFraction
        self.display = display
        self.content = content
    }

    public var body: some View {
        let dark = colorScheme == .dark
        GeometryReader { geo in
            if isPresented {
                ZStack(alignment: .bottom) {
                    palette.scrim
                        .ignoresSafeArea()
                        .onTapGesture { dismissSheet() }
                        .transition(.opacity)

                    VStack(spacing: 0) {
                        DomChatSheetDragHandle()
                        content()
                    }
                    .frame(maxWidth: 620)
                    .frame(maxHeight: geo.size.height * maxHeightFraction)
                    .background {
                        RoundedRectangle(cornerRadius: DomChatTokens.sheetRadius, style: .continuous)
                            .fill(Color.clear)
                            .adaptiveGlassSurface(
                                in: RoundedRectangle(cornerRadius: DomChatTokens.sheetRadius, style: .continuous),
                                kind: .uiChrome,
                                display: display,
                                subtleBorder: true
                            )
                    }
                    .clipShape(RoundedRectangle(cornerRadius: DomChatTokens.sheetRadius, style: .continuous))
                    .shadow(color: .black.opacity(dark ? 0.55 : 0.18), radius: 28, y: -4)
                    .padding(.horizontal, 8)
                    .padding(.bottom, max(8, geo.safeAreaInsets.bottom))
                    .offset(y: max(0, dragOffsetY))
                    .gesture(
                        DragGesture(minimumDistance: 12)
                            .onChanged { val in
                                if val.translation.height > 0 {
                                    dragOffsetY = val.translation.height
                                }
                            }
                            .onEnded { val in
                                if val.translation.height > 110 || val.predictedEndTranslation.height > 220 {
                                    dismissSheet()
                                } else {
                                    withAnimation(DomChatMotion.spring(response: 0.28, dampingFraction: 0.82, speed: animSpeed, reduceMotion: reduceMotion)) {
                                        dragOffsetY = 0
                                    }
                                }
                            }
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                .ignoresSafeArea(edges: .bottom)
            }
        }
        .animation(DomChatMotion.spring(response: 0.32, dampingFraction: 0.86, speed: animSpeed, reduceMotion: reduceMotion), value: isPresented)
    }

    private func dismissSheet() {
        DomChatKeyboard.dismiss()
        dragOffsetY = 0
        isPresented = false
    }
}

public extension View {
    func domChatFloatingSheet<Content: View>(
        isPresented: Binding<Bool>,
        maxHeightFraction: CGFloat = 0.86,
        display: DisplaySetting = DisplaySetting(),
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        overlay {
            DomChatFloatingSheet(
                isPresented: isPresented,
                maxHeightFraction: maxHeightFraction,
                display: display,
                content: content
            )
        }
    }
}
