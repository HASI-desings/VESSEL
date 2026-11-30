import Foundation

public enum WindowMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case fullscreen, windowed
    public var id: String { rawValue }
    public var displayName: String { self == .fullscreen ? "Fullscreen" : "Windowed (virtual desktop)" }
}

/// Per-game launch options. Decoding tolerates missing keys so older library files keep working.
public struct GameSettings: Codable, Hashable, Sendable {
    public var backend: GraphicsBackend = .d3dMetal
    public var esync: Bool = true
    public var msync: Bool = true
    public var retinaMode: Bool = false
    public var metalHUD: Bool = false
    public var advertiseAVX: Bool = false
    public var windowMode: WindowMode = .fullscreen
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
