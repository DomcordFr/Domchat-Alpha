import SwiftUI
import UIKit
import DomChatContracts

/// Hue/saturation/alpha color picker dialog with hex input, 6 preset swatches, and live preview
/// matching Android `TintColorPickerDialog.kt` (unblocks `glassTintHex` & `chatBubbleTintHex`).
public struct DomChatColorPickerDialog: View {
    private let title: String
    @Binding private var argbHex: UInt64
    private let onDismiss: () -> Void

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @State private var hue: Double = 0
    @State private var saturation: Double = 0
    @State private var brightness: Double = 0
    @State private var alpha: Double = 0.5
    @State private var hexInput: String = ""

    private let swatches: [UInt64] = [
        0x7E000000, // Pure Dark Glass
        0x7E1A1F2E, // Midnight Blue
        0x7E0F2922, // Seafoam
        0x7E2A1420, // Sakura
        0x7E29200E, // Amber
        0x00000000, // Transparent
    ]

    public init(title: String = "Pick Tint Color", argbHex: Binding<UInt64>, onDismiss: @escaping () -> Void) {
        self.title = title
        self._argbHex = argbHex
        self.onDismiss = onDismiss
    }

    private var previewColor: Color {
        Color(hue: hue, saturation: saturation, brightness: brightness, opacity: alpha)
    }

    public var body: some View {
        let dark = colorScheme == .dark
        ZStack {
            palette.scrim.ignoresSafeArea().onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(title)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(palette.onSurface)
                    Spacer()
                    Button("Done") {
                        applyToBinding()
                        onDismiss()
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primary)
                    .buttonStyle(.plain)
                }

                // Live Preview Swatch
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(rgbHex: 0x334155), Color(rgbHex: 0x0F172A)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 64)
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(previewColor)
                            .overlay(
                                Text("Glass Preview · \(formattedHex)")
                                    .font(.caption.monospaced().weight(.semibold))
                                    .foregroundStyle(alpha > 0.45 && brightness > 0.65 ? .black : .white)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(DomChatTokens.specularBorderGradient, lineWidth: 0.8)
                            )
                    }

                // 6 Preset Swatches
                HStack(spacing: 10) {
                    ForEach(swatches, id: \.self) { hex in
                        Button {
                            loadFromHex(hex)
                            applyToBinding()
                        } label: {
                            Circle()
                                .fill(hex == 0 ? Color.clear : Color(argbHex: hex))
                                .frame(width: 30, height: 30)
                                .overlay(
                                    Circle().strokeBorder(
                                        argbHex == hex ? palette.primary : palette.outlineVariant,
                                        lineWidth: argbHex == hex ? 2.0 : 0.7
                                    )
                                )
                                .overlay {
                                    if hex == 0 {
                                        Image(systemName: "circle.slash").font(.caption2).foregroundStyle(palette.onSurfaceVariant)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }

                sliderRow("Hue", value: $hue)
                sliderRow("Saturation", value: $saturation)
                sliderRow("Brightness", value: $brightness)
                sliderRow("Opacity", value: $alpha)

                HStack(spacing: 8) {
                    Text("#")
                        .font(.subheadline.monospaced().bold())
                        .foregroundStyle(palette.onSurfaceVariant)
                    TextField("AARRGGBB", text: $hexInput)
                        .font(.subheadline.monospaced())
                        .foregroundStyle(palette.onSurface)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.characters)
                        .onSubmit {
                            if let parsed = UInt64(hexInput.trimmingCharacters(in: .whitespaces), radix: 16) {
                                loadFromHex(hexInput.count == 6 ? (0xFF000000 | parsed) : parsed)
                                applyToBinding()
                            }
                        }
                }
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(palette.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .padding(18)
            .background(dark ? Color.black : palette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.7)
            )
            .padding(.horizontal, 22)
        }
        .onAppear { loadFromHex(argbHex) }
        .onChange(of: hue) { _, _ in syncHexField() }
        .onChange(of: saturation) { _, _ in syncHexField() }
        .onChange(of: brightness) { _, _ in syncHexField() }
        .onChange(of: alpha) { _, _ in syncHexField() }
    }

    private func sliderRow(_ label: String, value: Binding<Double>) -> some View {
        DomChatSlider(
            value: value,
            in: 0...1,
            label: label,
            valueFormatter: { String(format: "%.0f%%", $0 * 100) }
        )
    }

    private var formattedHex: String {
        String(format: "#%08llX", computeARGBHex())
    }

    private func computeARGBHex() -> UInt64 {
        let ui = UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: alpha)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        let ai = UInt64(max(0, min(255, Int(round(a * 255)))))
        let ri = UInt64(max(0, min(255, Int(round(r * 255)))))
        let gi = UInt64(max(0, min(255, Int(round(g * 255)))))
        let bi = UInt64(max(0, min(255, Int(round(b * 255)))))
        return (ai << 24) | (ri << 16) | (gi << 8) | bi
    }

    private func applyToBinding() {
        argbHex = computeARGBHex()
    }

    private func syncHexField() {
        hexInput = String(format: "%08llX", computeARGBHex())
    }

    private func loadFromHex(_ hex: UInt64) {
        let a = CGFloat((hex >> 24) & 0xFF) / 255.0
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        var h: CGFloat = 0, s: CGFloat = 0, br: CGFloat = 0, al: CGFloat = 0
        UIColor(red: r, green: g, blue: b, alpha: a).getHue(&h, saturation: &s, brightness: &br, alpha: &al)
        hue = Double(h)
        saturation = Double(s)
        brightness = Double(br)
        alpha = Double(a)
        hexInput = String(format: "%08llX", hex)
    }
}
