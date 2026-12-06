import SwiftUI
import DomChatContracts

public enum DomChatTokens {
    public static let cardRadius: CGFloat = 20
    public static let bubbleRadius: CGFloat = 18
    public static let sheetRadius: CGFloat = 28

    public static let specularBorderGradient = LinearGradient(
        colors: [
            Color.white.opacity(0.40),
            Color.white.opacity(0.12),
            Color.white.opacity(0.03),
            Color.clear,
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    public static let specularBorderSubtle = LinearGradient(
        colors: [
            Color.white.opacity(0.22),
            Color.white.opacity(0.06),
            Color.clear,
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    public static let lightSpecularBorder = LinearGradient(
        colors: [
            Color.black.opacity(0.12),
            Color.black.opacity(0.04),
            Color.clear,
        ],
        startPoint: .top,
        endPoint: .bottom
    )
}

public enum DomChatSurfaceKind: Sendable {
    case uiChrome
    case chatBubble
}

/// Three-tier native surface modifier:
/// - **Liquid Glass**: Native iOS 26 `.glassEffect(...)` with `.interactive()` physics, or iOS 18 `.ultraThinMaterial` + specular rim fallback.
/// - **Frosted Glass**: `.ultraThinMaterial` + dark Porter-Duff compositing (never milky white fills on dark mode) + `0.5pt` subtle rim.
/// - **Pure OLED**: Pitch `#000000` fill + `0.5pt` vertical-gradient `specularBorderSubtle` rim.
public struct AdaptiveGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let kind: DomChatSurfaceKind
    let display: DisplaySetting
    let interactive: Bool
    let subtleBorderInLiquid: Bool

    @Environment(\.colorScheme) private var colorScheme

    public init(
        shape: S,
        kind: DomChatSurfaceKind = .uiChrome,
        display: DisplaySetting,
        interactive: Bool = false,
        subtleBorderInLiquid: Bool = false
    ) {
        self.shape = shape
        self.kind = kind
        self.display = display
        self.interactive = interactive
        self.subtleBorderInLiquid = subtleBorderInLiquid
    }

    private var activeTier: SurfaceTier {
        switch kind {
        case .uiChrome: return display.uiSurfaceTier
        case .chatBubble: return display.resolvedBubbleTier
        }
    }

    private var effectiveTint: Color {
        let hex = kind == .uiChrome ? display.glassTintHex : display.chatBubbleTintHex
        let raw = Color(argbHex: hex)
        let alpha = kind == .uiChrome ? display.glassAlpha : display.chatBubbleAlpha
        if hex == 0 {
            return colorScheme == .dark ? Color.black.opacity(alpha) : Color.white.opacity(alpha)
        }
        return raw.opacity(max(0.05, min(0.85, Double((hex >> 24) & 0xFF) / 255.0 * 0.6 + alpha * 0.4)))
    }

    private var specularIntensity: Double {
        kind == .uiChrome ? display.glassSpecularIntensity : display.bubbleSpecularIntensity
    }

    @ViewBuilder
    public func body(content: Content) -> some View {
        switch activeTier {
        case .oled:
            content
                .background(Color.black, in: shape)
                .overlay(
                    shape.strokeBorder(
                        colorScheme == .dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder,
                        lineWidth: 0.5
                    )
                )

        case .frosted:
            let border = colorScheme == .dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder
            content
                .background {
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay(shape.fill(effectiveTint))
                }
                .overlay {
                    if specularIntensity > 0 {
                        shape.strokeBorder(border, lineWidth: 0.5)
                    }
                }

        case .liquidGlass:
            if #available(iOS 26, *) {
                let glassBase: Glass = .regular.tint(effectiveTint.opacity(0.65))
                let configuredGlass = (interactive && display.interactiveGlassPhysics) ? glassBase.interactive() : glassBase
                content
                    .glassEffect(configuredGlass, in: shape)
                    .overlay {
                        if subtleBorderInLiquid && specularIntensity > 0 {
                            shape.strokeBorder(DomChatTokens.specularBorderGradient, lineWidth: 0.75)
                                .opacity(specularIntensity)
                        }
                    }
            } else {
                let border = subtleBorderInLiquid
                    ? DomChatTokens.specularBorderGradient
                    : (colorScheme == .dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder)
                content
                    .background {
                        shape
                            .fill(.ultraThinMaterial)
                            .overlay(shape.fill(effectiveTint))
                    }
                    .overlay {
                        if (subtleBorderInLiquid || colorScheme == .dark) && specularIntensity > 0 {
                            shape.strokeBorder(border, lineWidth: subtleBorderInLiquid ? 0.75 : 0.5)
                                .opacity(subtleBorderInLiquid ? specularIntensity : 1.0)
                        }
                    }
            }
        }
    }
}

public extension View {
    func adaptiveGlassSurface<S: InsettableShape>(
        in shape: S,
        kind: DomChatSurfaceKind = .uiChrome,
        display: DisplaySetting,
        interactive: Bool = false,
        subtleBorder: Bool = false
    ) -> some View {
        modifier(
            AdaptiveGlassModifier(
                shape: shape,
                kind: kind,
                display: display,
                interactive: interactive,
                subtleBorderInLiquid: subtleBorder
            )
        )
    }

    @ViewBuilder
    func adaptiveScrollEdgeDissolve(edgeMaskHeight: CGFloat = 24) -> some View {
        if #available(iOS 26, *) {
            self.scrollEdgeEffectStyle(.soft, for: .all)
        } else {
            self.mask(
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: edgeMaskHeight)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: edgeMaskHeight)
                }
            )
        }
    }
}

/// Groups sibling Liquid Glass controls on iOS 26+ so their lenses blend and morph together smoothly.
public struct AdaptiveGlassContainer<Content: View>: View {
    private let spacing: CGFloat
    private let content: Content

    public init(spacing: CGFloat = 12, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
    }
}
