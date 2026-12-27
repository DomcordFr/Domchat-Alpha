import SwiftUI
import DomChatContracts

/// Living Liquid Tank slider matching Android `DomChatSlider.kt` geometry & behavior:
/// - `16pt` pill radius (`46pt` labeled / `36pt` compact), neutral silver-white liquid by default.
/// - Does NOT hijack vertical `ScrollView` (`minimumDistance: 8` horizontal drag threshold).
/// - Smoothly updates `@Binding value` live during drag + tilts & settles the `#000000` `12pt` badge.
public struct DomChatSlider: View {
    @Binding private var value: Double
    private let range: ClosedRange<Double>
    private let step: Double?
    private let label: String?
    private let stickyPoints: [Double]
    private let accent: Color
    private let display: DisplaySetting
    private let haptics: (any HapticPerforming)?
    private let valueFormatter: (Double) -> String
    private let onLiveChange: ((Double) -> Void)?

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.domChatAnimationSpeed) private var animSpeed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var localValue: Double
    @State private var isDragging = false
    @State private var badgeTiltDeg: Double = 0
    @State private var lastDragLocationX: CGFloat = 0
    @State private var lastTickStep: Int = -1
    @State private var activeStickyPoint: Double?
    @State private var tiltResetTask: Task<Void, Never>?

    public init(
        value: Binding<Double>,
        in range: ClosedRange<Double>,
        step: Double? = nil,
        label: String? = nil,
        stickyPoints: [Double] = [],
        accent: Color = Color(rgbHex: 0xE5E5EA),
        display: DisplaySetting = DisplaySetting(),
        haptics: (any HapticPerforming)? = nil,
        valueFormatter: @escaping (Double) -> String = { String(format: "%.0f%%", $0 * 100) },
        onLiveChange: ((Double) -> Void)? = nil
    ) {
        self._value = value
        self._localValue = State(initialValue: value.wrappedValue)
        self.range = range
        self.step = step
        self.label = label
        self.stickyPoints = stickyPoints
        self.accent = accent
        self.display = display
        self.haptics = haptics
        self.valueFormatter = valueFormatter
        self.onLiveChange = onLiveChange
    }

    private var shownValue: Double {
        isDragging ? localValue : value
    }

    private var normalized: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return max(0, min(1, (shownValue - range.lowerBound) / span))
    }

    private var trackHeight: CGFloat {
        label != nil ? 46 : 36
    }

    private var cornerRadius: CGFloat { 16 }

    public var body: some View {
        let dark = colorScheme == .dark
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let fillWidth = max(20, width * normalized)

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(dark ? Color.black.opacity(0.84) : palette.surfaceContainerHighest.opacity(0.65))
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                isDragging
                                    ? (dark ? DomChatTokens.specularBorderGradient : DomChatTokens.lightSpecularBorder)
                                    : (dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder),
                                lineWidth: isDragging ? 0.9 : 0.5
                            )
                    )

                // Living Liquid Tank fill with animated meniscus wave, suspended micro-particles & specular shimmer
                TimelineView(.animation(minimumInterval: isDragging ? (1.0 / 60.0) : (1.0 / 24.0), paused: reduceMotion)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let phase = t * (isDragging ? 3.8 : 1.45)
                    let shimmerPos = (t * 0.28).truncatingRemainder(dividingBy: 1.8) - 0.4
                    ZStack(alignment: .leading) {
                        Canvas { ctx, size in
                            let clampedW = min(size.width, max(20, size.width * normalized))
                            let h = size.height
                            let amp = isDragging ? 4.2 : 1.6

                            var path = Path()
                            path.move(to: .zero)
                            path.addLine(to: CGPoint(x: max(0, clampedW - amp), y: 0))
                            let steps = 16
                            for i in 0...steps {
                                let frac = CGFloat(i) / CGFloat(steps)
                                let y = frac * h
                                let wallGrip = sin(frac * .pi)
                                let wave = sin(Double(frac) * .pi * 1.65 + phase) * Double(amp) * Double(0.25 + 0.75 * wallGrip)
                                let swell = cos(Double(frac) * .pi * 2.5 - phase * 0.55) * Double(amp) * 0.28 * Double(wallGrip)
                                let x = min(size.width, max(4, clampedW + CGFloat(wave + swell)))
                                path.addLine(to: CGPoint(x: x, y: y))
                            }
                            path.addLine(to: CGPoint(x: 0, y: h))
                            path.closeSubpath()

                            ctx.clip(to: path)
                            let fillGrad = Gradient(colors: [
                                accent.opacity(dark ? (isDragging ? 0.66 : 0.44) : (isDragging ? 0.50 : 0.34)),
                                accent.opacity(dark ? (isDragging ? 0.34 : 0.22) : (isDragging ? 0.28 : 0.18)),
                            ])
                            ctx.fill(path, with: .linearGradient(fillGrad, startPoint: .zero, endPoint: CGPoint(x: clampedW, y: 0)))

                            // Suspended micro-particles drifting upward inside liquid
                            for p in 0..<24 {
                                let seed1 = Double((p * 73 + 19) % 100) / 100.0
                                let seed2 = Double((p * 41 + 53) % 100) / 100.0
                                let driftRate = isDragging ? 0.16 : 0.055
                                let fracY = (seed2 + t * driftRate).truncatingRemainder(dividingBy: 1.0)
                                let py = CGFloat(1.0 - fracY) * h
                                let px = CGFloat(seed1) * clampedW
                                let rBucket = Double((p * 29) % 10)
                                let r = CGFloat(0.65 + rBucket * 0.08)
                                let dotRect = CGRect(x: px - r, y: py - r, width: r * 2.0, height: r * 2.0)
                                let dotAlpha = 0.28 + seed2 * 0.35
                                ctx.fill(
                                    Path(ellipseIn: dotRect),
                                    with: .color(Color.white.opacity(dotAlpha))
                                )
                            }

                            // Diagonal shimmer sheen sweep across the liquid fill
                            let sx = CGFloat(shimmerPos) * size.width
                            let sheen = Gradient(colors: [.clear, Color.white.opacity(isDragging ? 0.22 : 0.12), .clear])
                            ctx.fill(
                                Path(CGRect(x: sx - 36, y: 0, width: 72, height: h)),
                                with: .linearGradient(sheen, startPoint: CGPoint(x: sx - 36, y: 0), endPoint: CGPoint(x: sx + 36, y: h))
                            )
                        }
                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    }
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill((dark ? Color.white : palette.onSurface).opacity(isDragging ? 0.92 : 0.70))
                            .frame(width: isDragging ? 4.5 : 3.0, height: trackHeight * 0.46)
                            .offset(x: max(6, min(width - 10, fillWidth - 9)))
                    }
                }

                // Internal label + value readout
                HStack {
                    if let label {
                        Text(label)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(palette.onSurface.opacity(0.94))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Text(valueFormatter(shownValue))
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(palette.onSurface.opacity(0.85))
                }
                .padding(.horizontal, 14)
            }
            .frame(height: trackHeight)
            .scaleEffect(x: isDragging ? 1.015 : 1.0, y: isDragging ? 1.08 : 1.0)
            .offset(y: isDragging ? -2 : 0)
            .animation(DomChatMotion.spring(response: 0.22, dampingFraction: 0.78, speed: animSpeed, reduceMotion: reduceMotion), value: isDragging)
            .overlay(alignment: .topLeading) {
                if isDragging {
                    Text(valueFormatter(shownValue))
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.black)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(DomChatTokens.specularBorderGradient, lineWidth: 0.75)
                                )
                        )
                        .rotationEffect(.degrees(badgeTiltDeg))
                        .offset(x: max(0, min(width - 68, fillWidth - 34)), y: -38)
                        .transition(.scale(scale: 0.75).combined(with: .opacity))
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 8, coordinateSpace: .local)
                    .onChanged { gesture in
                        // Avoid hijacking vertical scroll drags
                        if !isDragging && abs(gesture.translation.height) > abs(gesture.translation.width) * 1.4 {
                            return
                        }
                        if !isDragging {
                            isDragging = true
                            localValue = value
                            lastDragLocationX = gesture.location.x
                            activeStickyPoint = nil
                            haptics?.perform(.dragStart, enabled: display.enableUIHaptics)
                        }
                        let dx = gesture.location.x - lastDragLocationX
                        lastDragLocationX = gesture.location.x
                        badgeTiltDeg = max(-18, min(18, Double(dx) * 1.15))

                        // Auto-settle tilt back to 0 when pausing mid-drag
                        tiltResetTask?.cancel()
                        tiltResetTask = Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(90))
                            guard !Task.isCancelled else { return }
                            withAnimation(.easeOut(duration: 0.14)) {
                                badgeTiltDeg = 0
                            }
                        }

                        let frac = max(0, min(1, gesture.location.x / width))
                        let span = range.upperBound - range.lowerBound
                        var rawVal = range.lowerBound + frac * span

                        var snappedSticky: Double? = nil
                        for pt in stickyPoints where abs(rawVal - pt) <= span * 0.032 {
                            rawVal = pt
                            snappedSticky = pt
                            break
                        }
                        if let snappedSticky {
                            if activeStickyPoint != snappedSticky {
                                activeStickyPoint = snappedSticky
                                haptics?.perform(.pop, enabled: display.enableUIHaptics)
                            }
                        } else {
                            activeStickyPoint = nil
                            if let step, step > 0 {
                                rawVal = (rawVal / step).rounded() * step
                                rawVal = max(range.lowerBound, min(range.upperBound, rawVal))
                                let tickIdx = Int(((rawVal - range.lowerBound) / step).rounded())
                                if tickIdx != lastTickStep {
                                    lastTickStep = tickIdx
                                    haptics?.perform(.tick, enabled: display.enableUIHaptics)
                                }
                            }
                        }
                        localValue = rawVal
                        value = rawVal
                        onLiveChange?(rawVal)
                    }
                    .onEnded { _ in
                        tiltResetTask?.cancel()
                        if isDragging {
                            value = localValue
                            haptics?.perform(.dragEnd, enabled: display.enableUIHaptics)
                        }
                        isDragging = false
                        badgeTiltDeg = 0
                        activeStickyPoint = nil
                    }
            )
        }
        .frame(height: trackHeight + 2)
        .onChange(of: value) { _, newValue in
            if !isDragging {
                localValue = newValue
            }
        }
    }
}
