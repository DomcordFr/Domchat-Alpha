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
            Color.black.opacity(0.14),
            Color.black.opacity(0.05),
            Color.clear,
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    public static func chromaticRim(intensity: Double, dispersion: Double) -> LinearGradient {
        let s = max(0, min(1.5, intensity))
        let d = max(0, min(1.0, dispersion))
        if d <= 0.02 {
            return specularBorderGradient
        }
        return LinearGradient(
            colors: [
                Color(rgbHex: 0x9BE7FF).opacity(0.32 * s * d + 0.14 * s),
                Color.white.opacity(0.36 * s),
                Color(rgbHex: 0xFFC2E8).opacity(0.24 * s * d),
                Color.clear,
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

public enum DomChatSurfaceKind: Sendable {
    case uiChrome
    case chatBubble
}

/// Four-tier native surface modifier matching Android `LiquidGlass.kt`:
/// - **Balanced Glass (`liquidGlass`)**: Native iOS 26 `.glassEffect(...)` or `.ultraThinMaterial` + tuned tint/luminance/specular rim.
/// - **Full Water Lens (`fullWaterLens`)**: Higher-depth refractive lens with chromatic edge dispersion & stronger specular highlight.
/// - **Frosted Glass (`frosted`)**: `.ultraThinMaterial` + dark/light compositing driven by `glassBlur`/`chatBubbleBlur` & `enableBlurEffect`.
/// - **Pure OLED (`oled`)**: Pitch `#000000` fill (preserving chromatic accents like red Stop buttons) + `0.5pt` rim.
public struct AdaptiveGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let kind: DomChatSurfaceKind
    let display: DisplaySetting
    let interactive: Bool
    let subtleBorderInLiquid: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.domChatPalette) private var palette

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

    private var useLinkedChrome: Bool {
        kind == .chatBubble && display.linkChromeToGlass
    }

    private var rawTintHex: UInt64 {
        (kind == .uiChrome || useLinkedChrome) ? display.glassTintHex : display.chatBubbleTintHex
    }

    private var baseAlpha: Double {
        let a = (kind == .uiChrome || useLinkedChrome) ? display.glassAlpha : display.chatBubbleAlpha
        return max(0.0, min(0.95, a))
    }

    private var blurAmount: Double {
        guard display.enableBlurEffect else { return 0 }
        return (kind == .uiChrome || useLinkedChrome) ? display.glassBlur : display.chatBubbleBlur
    }

    private var depthScale: Double {
        (kind == .uiChrome || useLinkedChrome) ? display.glassDepthScale : display.bubbleDepthScale
    }

    private var specularIntensity: Double {
        (kind == .uiChrome || useLinkedChrome) ? display.glassSpecularIntensity : display.bubbleSpecularIntensity
    }

    private var effectiveTint: Color {
        let hex = rawTintHex
        if hex == 0 {
            let lumOffset = max(-0.15, min(0.15, (display.glassBaseLuminance - 0.5) * 0.25))
            if colorScheme == .dark {
                return Color(white: max(0, min(1, 0.04 + lumOffset))).opacity(baseAlpha)
            } else {
                return Color(white: max(0, min(1, 0.96 + lumOffset))).opacity(baseAlpha)
            }
        }
        let raw = Color(argbHex: hex)
        let tintAlpha = Double((hex >> 24) & 0xFF) / 255.0
        let combined = tintAlpha * 0.6 + baseAlpha * 0.4
        return raw.opacity(max(0.0, min(0.90, combined)))
    }

    private var isChromaticTint: Bool {
        guard rawTintHex != 0 else { return false }
        let r = Double((rawTintHex >> 16) & 0xFF) / 255.0
        let g = Double((rawTintHex >> 8) & 0xFF) / 255.0
        let b = Double(rawTintHex & 0xFF) / 255.0
        return max(r, max(g, b)) > 0.20
    }

    private var materialForBlur: Material {
        if !display.enableBlurEffect || blurAmount <= 0.5 {
            return .ultraThinMaterial
        } else if blurAmount < 6 {
            return .ultraThinMaterial
        } else if blurAmount < 16 {
            return .thinMaterial
        } else {
            return .regularMaterial
        }
    }

    @ViewBuilder
    public func body(content: Content) -> some View {
        let dark = colorScheme == .dark
        let subtleBorder = dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder

        switch activeTier {
        case .oled:
            content
                .background {
                    if dark {
                        (isChromaticTint ? effectiveTint : Color.black).clipShape(shape)
                    } else {
                        palette.surfaceContainer.clipShape(shape)
                    }
                }
                .overlay(
                    shape.strokeBorder(subtleBorder, lineWidth: 0.5)
                        .opacity(specularIntensity > 0 ? max(0.25, min(1.0, specularIntensity)) : 0)
                )

        case .frosted:
            content
                .background {
                    if display.enableBlurEffect && blurAmount > 0 {
                        shape
                            .fill(materialForBlur)
                            .overlay(shape.fill(effectiveTint))
                    } else {
                        shape.fill(dark ? Color(rgbHex: 0x101014).opacity(max(0.75, baseAlpha)) : palette.surfaceContainer)
                    }
                }
                .overlay {
                    if specularIntensity > 0 {
                        shape.strokeBorder(subtleBorder, lineWidth: 0.5)
                            .opacity(max(0.2, min(1.0, specularIntensity)))
                    }
                }

        case .liquidGlass, .fullWaterLens:
            let isFullLens = activeTier == .fullWaterLens
            let lensRim = DomChatTokens.chromaticRim(
                intensity: specularIntensity * (isFullLens ? 1.25 : 1.0),
                dispersion: isFullLens
                    ? (display.glassChromaticDispersion ? 0.75 : 0.45)
                    : (display.glassChromaticDispersion ? 0.45 : 0.0)
            )
            let rimWidth: CGFloat = isFullLens ? min(1.5, 0.7 + CGFloat(depthScale) * 0.14) : 0.5

            if #available(iOS 26, *) {
                // Keep dark glass deep black rather than Apple's bright grey default `.regular` slab
                let deepGlassTint = dark
                    ? (isChromaticTint ? effectiveTint : Color.black.opacity(max(0.72, baseAlpha)))
                    : effectiveTint
                let glassBase: Glass = .regular.tint(deepGlassTint)
                let configuredGlass = (interactive && display.interactiveGlassPhysics) ? glassBase.interactive() : glassBase
                content
                    .background(dark ? Color.black.opacity(0.65) : Color.clear, in: shape)
                    .glassEffect(configuredGlass, in: shape)
                    .overlay {
                        if specularIntensity > 0 {
                            shape.strokeBorder(dark ? lensRim : DomChatTokens.lightSpecularBorder, lineWidth: rimWidth)
                                .opacity(min(1.0, max(0.65, specularIntensity)))
                        }
                    }
            } else {
                content
                    .background {
                        if display.enableBlurEffect && blurAmount > 0 {
                            shape
                                .fill(materialForBlur)
                                .overlay(shape.fill(effectiveTint))
                        } else {
                            shape.fill(dark ? Color(rgbHex: 0x111116).opacity(max(0.72, baseAlpha)) : palette.surfaceContainer)
                        }
                    }
                    .overlay {
                        if specularIntensity > 0 {
                            shape.strokeBorder(
                                (subtleBorderInLiquid || isFullLens)
                                    ? (dark ? lensRim : DomChatTokens.lightSpecularBorder)
                                    : subtleBorder,
                                lineWidth: (subtleBorderInLiquid || isFullLens) ? rimWidth : 0.5
                            )
                            .opacity(min(1.0, specularIntensity))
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
