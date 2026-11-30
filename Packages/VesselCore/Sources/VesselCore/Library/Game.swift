import Foundation

public enum GameSource: String, Codable, Sendable {
    case manual, steam, startMenu, launcher, folderImport

    public var label: String {
        switch self {
        case .manual: return "Added manually"
        case .steam: return "Steam"
        case .startMenu: return "Start Menu"
        case .launcher: return "Launcher"
        case .folderImport: return "Imported folder"
        }
    }
}

public struct Game: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var bottleID: UUID
    /// Absolute Unix path to the program inside (or outside) the bottle.
    public var executablePath: String
    public var source: GameSource
    public var steamAppID: String?
    public var coverImagePath: String?
    public var totalPlaySeconds: Double
    public var lastPlayed: Date?
    public var addedAt: Date
    public var settings: GameSettings
    public var antiCheat: [String]
    public var isFavorite: Bool

    public init(id: UUID = UUID(), name: String, bottleID: UUID, executablePath: String,
                source: GameSource = .manual, steamAppID: String? = nil, coverImagePath: String? = nil,
                totalPlaySeconds: Double = 0, lastPlayed: Date? = nil, addedAt: Date = Date(),
                settings: GameSettings = GameSettings(), antiCheat: [String] = [], isFavorite: Bool = false) {
        self.id = id
        self.name = name
        self.bottleID = bottleID
        self.executablePath = executablePath
        self.source = source
        self.steamAppID = steamAppID
        self.coverImagePath = coverImagePath
        self.totalPlaySeconds = totalPlaySeconds
        self.lastPlayed = lastPlayed
        self.addedAt = addedAt
        self.settings = settings
        self.antiCheat = antiCheat
        self.isFavorite = isFavorite
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, bottleID, executablePath, source, steamAppID, coverImagePath
        case totalPlaySeconds, lastPlayed, addedAt, settings, antiCheat, isFavorite
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        bottleID = try c.decode(UUID.self, forKey: .bottleID)
        executablePath = try c.decode(String.self, forKey: .executablePath)
        source = try c.decodeIfPresent(GameSource.self, forKey: .source) ?? .manual
        steamAppID = try c.decodeIfPresent(String.self, forKey: .steamAppID)
        coverImagePath = try c.decodeIfPresent(String.self, forKey: .coverImagePath)
        totalPlaySeconds = try c.decodeIfPresent(Double.self, forKey: .totalPlaySeconds) ?? 0
        lastPlayed = try c.decodeIfPresent(Date.self, forKey: .lastPlayed)
        addedAt = try c.decodeIfPresent(Date.self, forKey: .addedAt) ?? Date()
        settings = try c.decodeIfPresent(GameSettings.self, forKey: .settings) ?? GameSettings()
        antiCheat = try c.decodeIfPresent([String].self, forKey: .antiCheat) ?? []
        isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
    }

    public var executableURL: URL { URL(fileURLWithPath: executablePath) }
    public var installFolder: URL { executableURL.deletingLastPathComponent() }

    public var formattedPlayTime: String {
        let minutes = Int(totalPlaySeconds / 60)
        if minutes < 1 { return totalPlaySeconds > 0 ? "< 1 min" : "Never played" }
        if minutes < 60 { return "\(minutes) min" }
        let hours = Double(minutes) / 60
        return hours < 10 ? String(format: "%.1f h", hours) : "\(Int(hours)) h"
    }
}
