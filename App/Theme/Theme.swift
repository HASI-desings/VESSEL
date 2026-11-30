import SwiftUI

/// VESSEL's visual language: near-black "void" surfaces, warm off-white type and a molten
/// ember → solar accent. Nothing here uses system blue.
enum Theme {
    // Surfaces
    static let void = Color(hex: 0x06060A)
    static let abyss = Color(hex: 0x0C0D13)
    static let basalt = Color(hex: 0x14151E)
    static let graphite = Color(hex: 0x1D1F2B)
    static let hairline = Color.white.opacity(0.07)
    static let hairlineStrong = Color.white.opacity(0.14)

    // Type
    static let bone = Color(hex: 0xF3EFE7)
    static let ash = Color(hex: 0x9C98A9)
    static let smoke = Color(hex: 0x64616F)

    // Accents
    static let ember = Color(hex: 0xFF5A2C)
    static let solar = Color(hex: 0xFFB13D)
    static let magma = Color(hex: 0xD9264F)
    static let ion = Color(hex: 0x37E2C2)
    static let warning = Color(hex: 0xFFB13D)
    static let danger = Color(hex: 0xFF3D5E)

    static let emberGradient = LinearGradient(colors: [ember, solar], startPoint: .leading, endPoint: .trailing)
    static let emberDiagonal = LinearGradient(colors: [magma, ember, solar], startPoint: .bottomLeading, endPoint: .topTrailing)
    static let voidGradient = LinearGradient(colors: [abyss, void], startPoint: .top, endPoint: .bottom)

    static let cardRadius: CGFloat = 18
    static let panelRadius: CGFloat = 22

    // Typography — expanded heavy display face for a cinematic, poster-like feel.
    static func display(_ size: CGFloat, weight: Font.Weight = .black) -> Font {
        .system(size: size, weight: weight).width(.expanded)
    }
    static func label(_ size: CGFloat = 11, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight).width(.expanded)
    }
    static let body = Font.system(size: 13)
    static let mono = Font.system(size: 12, design: .monospaced)

    static let spring = Animation.spring(response: 0.45, dampingFraction: 0.82)
    static let snappy = Animation.spring(response: 0.3, dampingFraction: 0.75)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }

    /// Parses "#RRGGBB"; falls back to the ember accent.
    init(hexString: String) {
        let cleaned = hexString.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        self.init(hex: UInt32(cleaned, radix: 16) ?? 0xFF5A2C)
    }
}

/// Deterministic palette per game name, used for generated cover posters.
enum PosterPalette {
    static let palettes: [(Color, Color, Color)] = [
        (Color(hex: 0xFF5A2C), Color(hex: 0x5B1030), Color(hex: 0x12060C)),
        (Color(hex: 0x37E2C2), Color(hex: 0x0E3B4A), Color(hex: 0x050C12)),
        (Color(hex: 0xB27CFF), Color(hex: 0x2B1450), Color(hex: 0x0A0614)),
        (Color(hex: 0xFFB13D), Color(hex: 0x5A2A07), Color(hex: 0x130A03)),
        (Color(hex: 0x4D8BFF), Color(hex: 0x10204F), Color(hex: 0x050816)),
        (Color(hex: 0xFF3D8B), Color(hex: 0x4A0B2D), Color(hex: 0x12030B)),
        (Color(hex: 0x9BE35A), Color(hex: 0x1F3D10), Color(hex: 0x070F04))
    ]

    static func palette(for name: String) -> (Color, Color, Color) {
        var hash: UInt64 = 1469598103934665603
        for byte in name.utf8 { hash = (hash ^ UInt64(byte)) &* 1099511628211 }
        return palettes[Int(hash % UInt64(palettes.count))]
    }
}
