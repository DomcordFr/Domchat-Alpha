import SwiftUI

/// Smooth launch reveal overlay matching Android `SplashReveal.kt`.
public struct SplashRevealOverlay: View {
    private let logoAssetName: String
    @State private var revealed = false
    @State private var scale: CGFloat = 0.86
    @State private var opacity: Double = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(logoAssetName: String = "AboutLogo") {
        self.logoAssetName = logoAssetName
    }

    public var body: some View {
        if !revealed {
            ZStack {
                Color.black.ignoresSafeArea()
                Image(logoAssetName, bundle: .main)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .scaleEffect(scale)
            }
            .opacity(opacity)
            .allowsHitTesting(false)
            .onAppear {
                if reduceMotion {
                    revealed = true
                    return
                }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.72)) {
                    scale = 1.04
                }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(320))
                    withAnimation(.timingCurve(0.22, 0.61, 0.36, 1.0, duration: 0.34)) {
                        scale = 1.18
                        opacity = 0.0
                    }
                    try? await Task.sleep(for: .milliseconds(360))
                    revealed = true
                }
            }
        }
    }
}
