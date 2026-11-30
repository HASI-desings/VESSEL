import Foundation

public enum WindowMode: String, Codable, CaseIterable, Sendable, Identifiable {
    /// A Wine desktop sized to the Mac's screen. The game never changes the display resolution,
    /// which avoids black or offset pictures with exclusive fullscreen under Wine on macOS.
    case desktop
    /// The game's own exclusive fullscreen.
    case fullscreen
    /// A Wine desktop window at a chosen resolution.
    case windowed
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .desktop: return "Fullscreen window"
        case .fullscreen: return "Exclusive fullscreen"
        case .windowed: return "Windowed"
        }
    }
}

/// Per-game launch options. Decoding tolerates missing keys so older library files keep working.
public struct GameSettings: Codable, Hashable, Sendable {
    public var backend: GraphicsBackend = .d3dMetal
    public var esync: Bool = true
    public var msync: Bool = true
    public var retinaMode: Bool = false
    public var metalHUD: Bool = false
    public var advertiseAVX: Bool = false
    public var windowMode: WindowMode = .desktop
    public var virtualDesktopResolution: String = "1920x1080"
    public var launchArguments: String = ""
    public var environment: [String: String] = [:]
    public var verboseLogging: Bool = false

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case backend, esync, msync, retinaMode, metalHUD, advertiseAVX, windowMode
        case virtualDesktopResolution, launchArguments, environment, verboseLogging
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = GameSettings()
        backend = try c.decodeIfPresent(GraphicsBackend.self, forKey: .backend) ?? d.backend
        esync = try c.decodeIfPresent(Bool.self, forKey: .esync) ?? d.esync
        msync = try c.decodeIfPresent(Bool.self, forKey: .msync) ?? d.msync
        retinaMode = try c.decodeIfPresent(Bool.self, forKey: .retinaMode) ?? d.retinaMode
        metalHUD = try c.decodeIfPresent(Bool.self, forKey: .metalHUD) ?? d.metalHUD
        advertiseAVX = try c.decodeIfPresent(Bool.self, forKey: .advertiseAVX) ?? d.advertiseAVX
        windowMode = try c.decodeIfPresent(WindowMode.self, forKey: .windowMode) ?? d.windowMode
        virtualDesktopResolution = try c.decodeIfPresent(String.self, forKey: .virtualDesktopResolution) ?? d.virtualDesktopResolution
        launchArguments = try c.decodeIfPresent(String.self, forKey: .launchArguments) ?? d.launchArguments
        environment = try c.decodeIfPresent([String: String].self, forKey: .environment) ?? d.environment
        verboseLogging = try c.decodeIfPresent(Bool.self, forKey: .verboseLogging) ?? d.verboseLogging
    }

    /// Accepts "1920x1080" / "1920 × 1080"; falls back to 1920x1080.
    public var sanitizedResolution: String {
        let digits = virtualDesktopResolution.lowercased()
            .replacingOccurrences(of: "×", with: "x")
            .replacingOccurrences(of: " ", with: "")
        let parts = digits.split(separator: "x").compactMap { Int($0) }
        guard parts.count == 2, (320...16384).contains(parts[0]), (200...16384).contains(parts[1]) else {
            return "1920x1080"
        }
        return "\(parts[0])x\(parts[1])"
    }
}
