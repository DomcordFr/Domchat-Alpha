import SwiftUI
import DomChatContracts

/// Living Liquid Slider with fluid gradient fill, idle wave/glow animation, and floating black glass value pill during drag.
public struct DomChatSlider: View {
    @Binding private var value: Double
    private let range: ClosedRange<Double>
    private let step: Double?
    private let accent: Color
    private let display: DisplaySetting
    private let valueFormatter: (Double) -> String

    @State private var isDragging = false
    @State private var dragVelocity: Double = 0
    @State private var lastDragValue: Double = 0
    @State private var lastDragDate: Date = Date()
    @State private var lastTickStep: Int = -1

    public init(
        value: Binding<Double>,
        in range: ClosedRange<Double>,
        step: Double? = nil,
        accent: Color = Color(rgbHex: 0x86D6BE),
        display: DisplaySetting = DisplaySetting(),
        valueFormatter: @escaping (Double) -> String = { String(format: "%.0f%%", $0 * 100) }
    ) {
        self._value = value
        self.range = range
        self.step = step
        self.accent = accent
        self.display = display
        self.valueFormatter = valueFormatter
    }

    private var normalized: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return max(0, min(1, (value - range.lowerBound) / span))
    }

    public var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let fillWidth = max(24, width * normalized)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(display.uiSurfaceTier == .oled ? 0.06 : 0.10))
                    .overlay(
                        Capsule()
                            .strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5)
                    )

                // Animated fluid fill track
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                accent.opacity(isDragging ? 0.95 : 0.78),
                                accent.opacity(isDragging ? 0.72 : 0.54),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: min(width, fillWidth))
                    .overlay(alignment: .trailing) {
                        Circle()
                            .fill(.white)
                            .frame(width: isDragging ? 20 : 16, height: isDragging ? 20 : 16)
                            .shadow(color: accent.opacity(0.45), radius: isDragging ? 8 : 3)
                            .padding(.trailing, 4)
                    }
                    .animation(.spring(duration: 0.24, bounce: 0.28), value: isDragging)
                    .animation(.interactiveSpring(response: 0.22, dampingFraction: 0.86), value: normalized)
            }
            .frame(height: 30)
            .overlay(alignment: .topLeading) {
                if isDragging {
                    Text(valueFormatter(value))
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(Color.black.opacity(0.88))
                                .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                        )
                        .offset(x: max(0, min(width - 64, fillWidth - 32)), y: -36)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !isDragging {
                            isDragging = true
                            lastDragDate = Date()
                            lastDragValue = value
                        }
                        let frac = max(0, min(1, gesture.location.x / width))
                        var rawVal = range.lowerBound + frac * (range.upperBound - range.lowerBound)
                        if let step, step > 0 {
                            rawVal = (rawVal / step).rounded() * step
                            rawVal = max(range.lowerBound, min(range.upperBound, rawVal))
                            let tickIdx = Int((rawVal / step).rounded())
                            if tickIdx != lastTickStep {
                                lastTickStep = tickIdx
                            }
                        }
                        let now = Date()
                        let dt = max(0.008, now.timeIntervalSince(lastDragDate))
                        dragVelocity = abs(rawVal - lastDragValue) / dt
                        lastDragValue = rawVal
                        lastDragDate = now
                        value = rawVal
                    }
                    .onEnded { _ in
                        isDragging = false
                        dragVelocity = 0
                    }
            )
            .sensoryFeedback(.selection, trigger: lastTickStep)
        }
        .frame(height: 32)
    }
}
