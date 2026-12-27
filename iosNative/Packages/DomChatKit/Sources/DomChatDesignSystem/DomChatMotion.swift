import SwiftUI

/// Motion system matching Android `DomChatMotion` & `ui/motion/{Entrance,ExpandableContent,PremiumMotion}.kt`
/// while honoring `accessibilityReduceMotion` and `DisplaySetting.animationSpeedMultiplier`.
public enum DomChatMotion {
    public static let pressScaleFactor: CGFloat = 0.97
    public static let lushGlide = Animation.timingCurve(0.22, 0.61, 0.36, 1.0)

    public static func scaledDuration(_ baseSeconds: Double, speed: Double = 1.0, reduceMotion: Bool = false) -> Double {
        if reduceMotion { return 0.01 }
        let clamped = max(0.25, min(3.0, speed))
        return baseSeconds / clamped
    }

    public static func spring(
        response: Double = 0.32,
        dampingFraction: Double = 0.86,
        speed: Double = 1.0,
        reduceMotion: Bool = false
    ) -> Animation {
        if reduceMotion { return .linear(duration: 0.01) }
        let clamped = max(0.25, min(3.0, speed))
        return .spring(response: response / clamped, dampingFraction: dampingFraction)
    }

    public static func pressSpring(speed: Double = 1.0, reduceMotion: Bool = false) -> Animation {
        spring(response: 0.20, dampingFraction: 0.55, speed: speed, reduceMotion: reduceMotion)
    }

    public static func glide(duration: Double = 0.30, speed: Double = 1.0, reduceMotion: Bool = false) -> Animation {
        if reduceMotion { return .linear(duration: 0.01) }
        return .timingCurve(0.22, 0.61, 0.36, 1.0, duration: scaledDuration(duration, speed: speed, reduceMotion: false))
    }

    /// Matches Android `SettingPage.kt` / `Entrance.kt` (45ms step, max 900ms stagger).
    public static func entranceDelay(index: Int, stepSeconds: Double = 0.045, maxDelay: Double = 0.90) -> Double {
        min(maxDelay, Double(max(0, index)) * stepSeconds)
    }
}

// MARK: - Process-Lifetime One-Shot Registries (Matches Android `EntrancePlayed` & `MessageRevealPlayed`)

@MainActor
public final class DomChatEntrancePlayed {
    private static let maxCount = 4096
    private static var played: Set<String> = []

    public static func markIfNew(_ key: String) -> Bool {
        if played.count >= maxCount { played.removeAll() }
        return played.insert(key).inserted
    }

    public static func reset() {
        played.removeAll()
    }
}

@MainActor
public final class DomChatMessageRevealPlayed {
    private static let maxCount = 4096
    private static var played: Set<String> = []

    public static func markIfNew(_ key: String) -> Bool {
        if played.count >= maxCount { played.removeAll() }
        return played.insert(key).inserted
    }

    public static func hasPlayed(_ key: String) -> Bool {
        played.contains(key)
    }

    public static func reset() {
        played.removeAll()
    }
}

// MARK: - One-Shot Staggered Entrance (`Entrance.kt`: 0.94->1.0 scale, 28pt slide, spring 0.74/260)

public struct DomChatEntranceModifier: ViewModifier {
    private let key: String?
    private let index: Int
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.domChatAnimationSpeed) private var speed

    public init(index: Int, key: String? = nil) {
        self.index = index
        self.key = key
    }

    public func body(content: Content) -> some View {
        let shouldShow = appeared || reduceMotion
        content
            .opacity(shouldShow ? 1 : 0)
            .scaleEffect(shouldShow ? 1.0 : 0.94)
            .offset(y: shouldShow ? 0 : 28)
            .onAppear {
                guard !appeared else { return }
                if let key, !DomChatEntrancePlayed.markIfNew(key) {
                    appeared = true
                    return
                }
                let delay = DomChatMotion.entranceDelay(index: index)
                withAnimation(DomChatMotion.spring(response: 0.36, dampingFraction: 0.74, speed: speed, reduceMotion: reduceMotion).delay(delay)) {
                    appeared = true
                }
            }
    }
}

// MARK: - Liquid Curtain Unfold (`ExpandableContent.kt`)

public struct DomChatExpandableContent<Content: View>: View {
    private let visible: Bool
    private let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.domChatAnimationSpeed) private var speed

    public init(visible: Bool, @ViewBuilder content: @escaping () -> Content) {
        self.visible = visible
        self.content = content
    }

    public var body: some View {
        ZStack(alignment: .top) {
            if visible {
                content()
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .top)),
                                removal: .opacity.combined(with: .scale(scale: 0.96, anchor: .top))
                            )
                    )
            }
        }
        .clipped()
        .animation(
            DomChatMotion.spring(
                response: visible ? 0.44 : 0.30,
                dampingFraction: 0.92,
                speed: speed,
                reduceMotion: reduceMotion
            ),
            value: visible
        )
    }
}

// MARK: - Vertical Odometer Counter (`RollingCounterText` in `PremiumMotion.kt`)

public struct RollingCounterText: View {
    private let count: Int
    private let formatter: (Int) -> String
    private let font: Font
    private let color: Color

    @State private var lastCount: Int

    public init(
        count: Int,
        font: Font = .system(size: 12, weight: .medium).monospacedDigit(),
        color: Color = .white,
        formatter: @escaping (Int) -> String = { "\($0)" }
    ) {
        self.count = count
        self.font = font
        self.color = color
        self.formatter = formatter
        self._lastCount = State(initialValue: count)
    }

    public var body: some View {
        Text(formatter(count))
            .font(font)
            .foregroundStyle(color)
            .lineLimit(1)
            .id(count)
            .contentTransition(.numericText(countsDown: count < lastCount))
            .animation(.spring(response: 0.32, dampingFraction: 0.86), value: count)
            .onChange(of: count) { oldVal, _ in
                lastCount = oldVal
            }
    }
}

// MARK: - Stroke-Drawn Checkmark (`AnimatedCheckmarkPath` in `PremiumMotion.kt`)

public struct AnimatedCheckmarkPath: View {
    private let color: Color
    private let lineWidth: CGFloat
    private let duration: Double

    @State private var trimEnd: CGFloat = 0

    public init(color: Color = .white, lineWidth: CGFloat = 2.2, duration: Double = 0.52) {
        self.color = color
        self.lineWidth = lineWidth
        self.duration = duration
    }

    public var body: some View {
        CheckmarkShape()
            .trim(from: 0, to: trimEnd)
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            .onAppear {
                withAnimation(.easeInOut(duration: duration)) {
                    trimEnd = 1
                }
            }
    }
}

private struct CheckmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.width * 0.18, y: rect.height * 0.54))
        p.addLine(to: CGPoint(x: rect.width * 0.41, y: rect.height * 0.76))
        p.addLine(to: CGPoint(x: rect.width * 0.84, y: rect.height * 0.26))
        return p
    }
}

// MARK: - Rotating Specular Orbital Ring (`OrbitalStatusRing` in `PremiumMotion.kt`)

public struct OrbitalStatusRing: View {
    private let lineWidth: CGFloat
    private let color: Color
    private let duration: Double

    @State private var angle: Double = 0

    public init(lineWidth: CGFloat = 1.5, color: Color = .white, duration: Double = 1.65) {
        self.lineWidth = lineWidth
        self.color = color
        self.duration = duration
    }

    public var body: some View {
        Circle()
            .strokeBorder(
                AngularGradient(
                    colors: [
                        color.opacity(0.95),
                        color.opacity(0.35),
                        .clear,
                        .clear,
                        color.opacity(0.70),
                    ],
                    center: .center
                ),
                lineWidth: lineWidth
            )
            .rotationEffect(.degrees(angle))
            .onAppear {
                withAnimation(.linear(duration: duration).repeatForever(autoreverses: false)) {
                    angle = 360
                }
            }
    }
}

// MARK: - One-Shot Diagonal Specular Sweep (`specularSweepOnTrigger` in `PremiumMotion.kt`)

public struct SpecularSweepModifier<Trigger: Equatable>: ViewModifier {
    private let trigger: Trigger
    private let tint: Color
    private let peakAlpha: Double
    private let duration: Double

    @State private var progress: CGFloat = 2.0
    @State private var initialized = false

    public init(trigger: Trigger, tint: Color = .white, peakAlpha: Double = 0.16, duration: Double = 0.78) {
        self.trigger = trigger
        self.tint = tint
        self.peakAlpha = peakAlpha
        self.duration = duration
    }

    public func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { geo in
                    let w = max(1, geo.size.width)
                    let cx = progress * w
                    if progress >= -0.6 && progress <= 1.75 {
                        LinearGradient(
                            colors: [
                                .clear,
                                tint.opacity(peakAlpha * 0.28),
                                tint.opacity(peakAlpha),
                                tint.opacity(peakAlpha * 0.28),
                                .clear,
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .frame(width: w * 0.64)
                        .offset(x: cx - w * 0.32)
                        .allowsHitTesting(false)
                    }
                }
                .clipped()
            }
            .onChange(of: trigger) { _, _ in
                if !initialized {
                    initialized = true
                }
                progress = -0.55
                withAnimation(.easeInOut(duration: duration)) {
                    progress = 1.75
                }
            }
            .onAppear { initialized = true }
    }
}

// MARK: - Shimmer Specular Sweep Skeleton Overlay

public struct ShimmerSweepModifier: ViewModifier {
    private let active: Bool
    private let peakAlpha: Double
    private let duration: Double
    @State private var phase: CGFloat = -0.8

    public init(active: Bool = true, peakAlpha: Double = 0.14, duration: Double = 1.6) {
        self.active = active
        self.peakAlpha = peakAlpha
        self.duration = duration
    }

    public func body(content: Content) -> some View {
        content
            .overlay {
                if active {
                    GeometryReader { geo in
                        let w = max(1, geo.size.width)
                        LinearGradient(
                            colors: [
                                .clear,
                                Color.white.opacity(peakAlpha * 0.28),
                                Color.white.opacity(peakAlpha),
                                Color.white.opacity(peakAlpha * 0.28),
                                .clear,
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .frame(width: w * 0.65)
                        .offset(x: phase * w)
                    }
                    .clipped()
                    .allowsHitTesting(false)
                    .onAppear {
                        withAnimation(.linear(duration: duration).repeatForever(autoreverses: false)) {
                            phase = 1.6
                        }
                    }
                }
            }
    }
}

// MARK: - Dual Counter-Rotating Orbital Loader (`JanitorOrbitalLoader`)

public struct JanitorOrbitalLoader: View {
    private let size: CGFloat
    @State private var rotOuter: Double = 0
    @State private var rotInner: Double = 360
    @State private var pulse: CGFloat = 0.8

    public init(size: CGFloat = 54) {
        self.size = size
    }

    public var body: some View {
        ZStack {
            Circle()
                .strokeBorder(
                    AngularGradient(
                        colors: [.white.opacity(0.95), .white.opacity(0.25), .clear, .white.opacity(0.75)],
                        center: .center
                    ),
                    lineWidth: 1.5
                )
                .rotationEffect(.degrees(rotOuter))
                .opacity(0.7 + 0.3 * Double(pulse - 0.8) / 0.35)

            Circle()
                .strokeBorder(
                    AngularGradient(
                        colors: [.clear, .white.opacity(0.85), .clear],
                        center: .center
                    ),
                    lineWidth: 1.0
                )
                .frame(width: size * 0.60, height: size * 0.60)
                .rotationEffect(.degrees(rotInner))

            Circle()
                .fill(Color.white)
                .frame(width: size * 0.22, height: size * 0.22)
                .scaleEffect(pulse)
                .opacity(0.75 + 0.25 * Double(pulse - 0.8) / 0.35)
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) { rotOuter = 360 }
            withAnimation(.linear(duration: 2.1).repeatForever(autoreverses: false)) { rotInner = 0 }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = 1.15 }
        }
    }
}

public extension View {
    func domChatEntrance(index: Int, key: String? = nil) -> some View {
        modifier(DomChatEntranceModifier(index: index, key: key))
    }

    func specularSweepOnTrigger<T: Equatable>(
        _ trigger: T,
        tint: Color = .white,
        peakAlpha: Double = 0.16,
        duration: Double = 0.78
    ) -> some View {
        modifier(SpecularSweepModifier(trigger: trigger, tint: tint, peakAlpha: peakAlpha, duration: duration))
    }

    func domChatShimmerSweep(active: Bool = true, peakAlpha: Double = 0.14, duration: Double = 1.6) -> some View {
        modifier(ShimmerSweepModifier(active: active, peakAlpha: peakAlpha, duration: duration))
    }
}
