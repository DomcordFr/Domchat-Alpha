import SwiftUI

/// Motion system matching Android `DomChatMotion` (`0.86 / 260`, `pressScale 0.97`, `LushGlideEasing`)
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

    public static func entranceDelay(index: Int, stepSeconds: Double = 0.032, maxDelay: Double = 0.28) -> Double {
        min(maxDelay, Double(max(0, index)) * stepSeconds)
    }
}

public struct DomChatEntranceModifier: ViewModifier {
    private let index: Int
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.domChatAnimationSpeed) private var speed

    public init(index: Int) {
        self.index = index
    }

    public func body(content: Content) -> some View {
        content
            .opacity(appeared || reduceMotion ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 10)
            .onAppear {
                guard !appeared else { return }
                let delay = DomChatMotion.entranceDelay(index: index)
                withAnimation(DomChatMotion.glide(duration: 0.28, speed: speed, reduceMotion: reduceMotion).delay(delay)) {
                    appeared = true
                }
            }
    }
}

public extension View {
    func domChatEntrance(index: Int) -> some View {
        modifier(DomChatEntranceModifier(index: index))
    }
}
