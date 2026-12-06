import SwiftUI
import DomChatContracts

public extension Color {
    init(argbHex: UInt64) {
        let a = Double((argbHex >> 24) & 0xFF) / 255.0
        let r = Double((argbHex >> 16) & 0xFF) / 255.0
        let g = Double((argbHex >> 8) & 0xFF) / 255.0
        let b = Double(argbHex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    init(rgbHex: UInt32, opacity: Double = 1.0) {
        let r = Double((rgbHex >> 16) & 0xFF) / 255.0
        let g = Double((rgbHex >> 8) & 0xFF) / 255.0
        let b = Double(rgbHex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }

    init?(cssHex: String) {
        var cleaned = cssHex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard let val = UInt64(cleaned, radix: 16) else { return nil }
        switch cleaned.count {
        case 6:
            self.init(rgbHex: UInt32(val))
        case 8:
            self.init(argbHex: val)
        default:
            return nil
        }
    }
}

public struct DomChatThemePalette: Sendable {
    public let id: ThemePaletteID
    public let primary: Color
    public let onPrimary: Color
    public let primaryContainer: Color
    public let background: Color
    public let surface: Color
    public let surfaceContainer: Color
    public let onSurface: Color
    public let onSurfaceVariant: Color
    public let outline: Color

    public static func resolve(id: ThemePaletteID, dark: Bool, isOled: Bool) -> DomChatThemePalette {
        let base: DomChatThemePalette = switch id {
        case .oledLiquidGlass:
            dark
                ? DomChatThemePalette(
                    id: id,
                    primary: .white,
                    onPrimary: .black,
                    primaryContainer: Color(rgbHex: 0x2C2C2E),
                    background: .black,
                    surface: Color(rgbHex: 0x14141A),
                    surfaceContainer: Color(rgbHex: 0x1A1B22),
                    onSurface: Color(rgbHex: 0xF2F2F7),
                    onSurfaceVariant: Color(rgbHex: 0xA5A5B0),
                    outline: Color(rgbHex: 0x323340)
                )
                : DomChatThemePalette(
                    id: id,
                    primary: Color(rgbHex: 0x1C1C1E),
                    onPrimary: .white,
                    primaryContainer: Color(rgbHex: 0xE5E5EA),
                    background: Color(rgbHex: 0xF2F2F7),
                    surface: .white,
                    surfaceContainer: Color(rgbHex: 0xFFFFFF),
                    onSurface: Color(rgbHex: 0x1C1C1E),
                    onSurfaceVariant: Color(rgbHex: 0x6C6C70),
                    outline: Color(rgbHex: 0xD1D1D6)
                )
        case .oledBlackWhite:
            dark
                ? DomChatThemePalette(
                    id: id,
                    primary: .white,
                    onPrimary: .black,
                    primaryContainer: Color(rgbHex: 0x1A1A1A),
                    background: .black,
                    surface: Color(rgbHex: 0x080808),
                    surfaceContainer: Color(rgbHex: 0x0E0E0E),
                    onSurface: Color(rgbHex: 0xEDEDED),
                    onSurfaceVariant: Color(rgbHex: 0xA0A0A0),
                    outline: Color(rgbHex: 0x262626)
                )
                : DomChatThemePalette(
                    id: id,
                    primary: .black,
                    onPrimary: .white,
                    primaryContainer: Color(rgbHex: 0xE5E5E5),
                    background: .white,
                    surface: Color(rgbHex: 0xFAFAFA),
                    surfaceContainer: Color(rgbHex: 0xF0F0F0),
                    onSurface: Color(rgbHex: 0x0A0A0A),
                    onSurfaceVariant: Color(rgbHex: 0x333333),
                    outline: Color(rgbHex: 0xCCCCCC)
                )
        case .seafoamMint:
            dark
                ? DomChatThemePalette(
                    id: id,
                    primary: Color(rgbHex: 0x86D6BE),
                    onPrimary: Color(rgbHex: 0x00382D),
                    primaryContainer: Color(rgbHex: 0x005142),
                    background: Color(rgbHex: 0x0F1513),
                    surface: Color(rgbHex: 0x0F1513),
                    surfaceContainer: Color(rgbHex: 0x1B211F),
                    onSurface: Color(rgbHex: 0xDEE4E0),
                    onSurfaceVariant: Color(rgbHex: 0xBFC9C4),
                    outline: Color(rgbHex: 0x3F4945)
                )
                : DomChatThemePalette(
                    id: id,
                    primary: Color(rgbHex: 0x0E6B58),
                    onPrimary: .white,
                    primaryContainer: Color(rgbHex: 0xA2F2DA),
                    background: Color(rgbHex: 0xF5FBF7),
                    surface: Color(rgbHex: 0xF5FBF7),
                    surfaceContainer: Color(rgbHex: 0xE9EFEB),
                    onSurface: Color(rgbHex: 0x171D1B),
                    onSurfaceVariant: Color(rgbHex: 0x3F4945),
                    outline: Color(rgbHex: 0xBFC9C4)
                )
        case .ocean:
            dark
                ? DomChatThemePalette(
                    id: id,
                    primary: Color(rgbHex: 0x8BD0EF),
                    onPrimary: Color(rgbHex: 0x003546),
                    primaryContainer: Color(rgbHex: 0x004D64),
                    background: Color(rgbHex: 0x0F1417),
                    surface: Color(rgbHex: 0x0F1417),
                    surfaceContainer: Color(rgbHex: 0x1B2023),
                    onSurface: Color(rgbHex: 0xDFE3E7),
                    onSurfaceVariant: Color(rgbHex: 0xC0C8CD),
                    outline: Color(rgbHex: 0x40484C)
                )
                : DomChatThemePalette(
                    id: id,
                    primary: Color(rgbHex: 0x116682),
                    onPrimary: .white,
                    primaryContainer: Color(rgbHex: 0xBDE9FF),
                    background: Color(rgbHex: 0xF6FAFD),
                    surface: Color(rgbHex: 0xF6FAFD),
                    surfaceContainer: Color(rgbHex: 0xEAEEF2),
                    onSurface: Color(rgbHex: 0x171C1F),
                    onSurfaceVariant: Color(rgbHex: 0x40484C),
                    outline: Color(rgbHex: 0xC0C8CD)
                )
        case .sakura:
            dark
                ? DomChatThemePalette(
                    id: id,
                    primary: Color(rgbHex: 0xFFB2BC),
                    onPrimary: Color(rgbHex: 0x561D28),
                    primaryContainer: Color(rgbHex: 0x72333E),
                    background: Color(rgbHex: 0x1A1112),
                    surface: Color(rgbHex: 0x1A1112),
                    surfaceContainer: Color(rgbHex: 0x261D1E),
                    onSurface: Color(rgbHex: 0xF0DEDF),
                    onSurfaceVariant: Color(rgbHex: 0xD7C1C3),
                    outline: Color(rgbHex: 0x524345)
                )
                : DomChatThemePalette(
                    id: id,
                    primary: Color(rgbHex: 0x8E4955),
                    onPrimary: .white,
                    primaryContainer: Color(rgbHex: 0xFFFFD9DD),
                    background: Color(rgbHex: 0xFFF8F7),
                    surface: Color(rgbHex: 0xFFF8F7),
                    surfaceContainer: Color(rgbHex: 0xFBEAEB),
                    onSurface: Color(rgbHex: 0x22191A),
                    onSurfaceVariant: Color(rgbHex: 0x524345),
                    outline: Color(rgbHex: 0xD7C1C3)
                )
        case .spring:
            dark
                ? DomChatThemePalette(
                    id: id,
                    primary: Color(rgbHex: 0xB1D18A),
                    onPrimary: Color(rgbHex: 0x1F3701),
                    primaryContainer: Color(rgbHex: 0x354E16),
                    background: Color(rgbHex: 0x12140E),
                    surface: Color(rgbHex: 0x12140E),
                    surfaceContainer: Color(rgbHex: 0x1E201A),
                    onSurface: Color(rgbHex: 0xE2E3D8),
                    onSurfaceVariant: Color(rgbHex: 0xC5C8BA),
                    outline: Color(rgbHex: 0x44483D)
                )
                : DomChatThemePalette(
                    id: id,
                    primary: Color(rgbHex: 0x4C662B),
                    onPrimary: .white,
                    primaryContainer: Color(rgbHex: 0xCDEDA3),
                    background: Color(rgbHex: 0xF9FAEF),
                    surface: Color(rgbHex: 0xF9FAEF),
                    surfaceContainer: Color(rgbHex: 0xEEEFE3),
                    onSurface: Color(rgbHex: 0x1A1C16),
                    onSurfaceVariant: Color(rgbHex: 0x44483D),
                    outline: Color(rgbHex: 0xC5C8BA)
                )
        case .autumn:
            dark
                ? DomChatThemePalette(
                    id: id,
                    primary: Color(rgbHex: 0xE3C46D),
                    onPrimary: Color(rgbHex: 0x3D2F00),
                    primaryContainer: Color(rgbHex: 0x584400),
                    background: Color(rgbHex: 0x16130B),
                    surface: Color(rgbHex: 0x16130B),
                    surfaceContainer: Color(rgbHex: 0x231F17),
                    onSurface: Color(rgbHex: 0xEAE1D4),
                    onSurfaceVariant: Color(rgbHex: 0xCFC6B4),
                    outline: Color(rgbHex: 0x4C4639)
                )
                : DomChatThemePalette(
                    id: id,
                    primary: Color(rgbHex: 0x735C0C),
                    onPrimary: .white,
                    primaryContainer: Color(rgbHex: 0xFFE08B),
                    background: Color(rgbHex: 0xFFF8F1),
                    surface: Color(rgbHex: 0xFFF8F1),
                    surfaceContainer: Color(rgbHex: 0xF5EDDF),
                    onSurface: Color(rgbHex: 0x1F1B13),
                    onSurfaceVariant: Color(rgbHex: 0x4C4639),
                    outline: Color(rgbHex: 0xCFC6B4)
                )
        case .black:
            dark
                ? DomChatThemePalette(
                    id: id,
                    primary: Color(rgbHex: 0xEBEBEB),
                    onPrimary: Color(rgbHex: 0x343434),
                    primaryContainer: Color(rgbHex: 0x3B3B3B),
                    background: Color(rgbHex: 0x1C1C1C),
                    surface: Color(rgbHex: 0x1C1C1C),
                    surfaceContainer: Color(rgbHex: 0x2A2A2A),
                    onSurface: Color(rgbHex: 0xFCFCFC),
                    onSurfaceVariant: Color(rgbHex: 0xB5B5B5),
                    outline: Color(rgbHex: 0x444444)
                )
                : DomChatThemePalette(
                    id: id,
                    primary: Color(rgbHex: 0x606060),
                    onPrimary: .white,
                    primaryContainer: Color(rgbHex: 0xE6E6E6),
                    background: .white,
                    surface: .white,
                    surfaceContainer: Color(rgbHex: 0xF7F7F7),
                    onSurface: Color(rgbHex: 0x252525),
                    onSurfaceVariant: Color(rgbHex: 0x444444),
                    outline: Color(rgbHex: 0xEBEBEB)
                )
        }

        if isOled && dark {
            return DomChatThemePalette(
                id: base.id,
                primary: base.primary,
                onPrimary: base.onPrimary,
                primaryContainer: base.primaryContainer,
                background: .black,
                surface: .black,
                surfaceContainer: .black,
                onSurface: base.onSurface,
                onSurfaceVariant: base.onSurfaceVariant,
                outline: Color(rgbHex: 0x262626)
            )
        }
        return base
    }
}
