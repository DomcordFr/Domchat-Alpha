import SwiftUI
import DomChatContracts

/// Living Liquid Tank v4 Slider with 120fps drag performance:
/// - Holds `localValue` locally during drag and writes to `@Binding` only on drag end (no 120Hz `SettingsStore` storms).
/// - `46pt` height with internal label/value text or `36pt` compact bar.
/// - Drag lift (`y: -2`, `scaleX: 1.018`, `scaleY: 1.12`), floating tilted value pill (`-18°..+18°`), sticky snaps (`3.2%` -> `Pop`), discrete ticks (`Tick`).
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

    @State private var localValue: Double
    @State private var isDragging = false
    @State private var badgeTiltDeg: Double = 0
    @State private var lastDragLocationX: CGFloat = 0
    @State private var lastTickStep: Int = -1
    @State private var activeStickyPoint: Double?

    public init(
        value: Binding<Double>,
        in range: ClosedRange<Double>,
        step: Double? = nil,
        label: String? = nil,
        stickyPoints: [Double] = [],
        accent: Color = Color(rgbHex: 0x86D6BE),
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

    public var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let fillWidth = max(24, width * normalized)

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: trackHeight / 2, style: .continuous)
                    .fill(Color.black.opacity(0.78))
                    .overlay(
                        RoundedRectangle(cornerRadius: trackHeight / 2, style: .continuous)
                            .strokeBorder(
                                isDragging ? DomChatTokens.specularBorderGradient : DomChatTokens.specularBorderSubtle,
                                lineWidth: isDragging ? 0.9 : 0.5
                            )
                    )

                // Fluid gradient meniscus fill
                RoundedRectangle(cornerRadius: trackHeight / 2, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                accent.opacity(isDragging ? 0.72 : 0.52),
                                accent.opacity(isDragging ? 0.45 : 0.30),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: min(width, fillWidth))
                    .overlay(alignment: .trailing) {
                        Capsule()
                            .fill(Color.white.opacity(isDragging ? 0.92 : 0.72))
                            .frame(width: isDragging ? 5 : 3.5, height: trackHeight * 0.46)
                            .padding(.trailing, 7)
                    }

                // Internal label + value readout
                HStack {
                    if let label {
                        Text(label)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Text(valueFormatter(shownValue))
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .padding(.horizontal, 14)
            }
            .frame(height: trackHeight)
            .scaleEffect(x: isDragging ? 1.018 : 1.0, y: isDragging ? 1.12 : 1.0)
            .offset(y: isDragging ? -2 : 0)
            .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isDragging)
            .overlay(alignment: .topLeading) {
                if isDragging {
                    Text(valueFormatter(shownValue))
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(Color.black.opacity(0.94))
                                .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderGradient, lineWidth: 0.75))
                        )
                        .rotationEffect(.degrees(badgeTiltDeg))
                        .offset(x: max(0, min(width - 68, fillWidth - 34)), y: -38)
                        .transition(.scale(scale: 0.72).combined(with: .opacity))
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !isDragging {
                            isDragging = true
                            localValue = value
                            lastDragLocationX = gesture.location.x
                            activeStickyPoint = nil
                        }
                        let dx = gesture.location.x - lastDragLocationX
                        lastDragLocationX = gesture.location.x
                        badgeTiltDeg = max(-18, min(18, Double(dx) * 1.15))

                        let frac = max(0, min(1, gesture.location.x / width))
                        let span = range.upperBound - range.lowerBound
                        var rawVal = range.lowerBound + frac * span

                        // Sticky snap points (~3.2% of span)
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
                        onLiveChange?(rawVal)
                    }
                    .onEnded { _ in
                        value = localValue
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
