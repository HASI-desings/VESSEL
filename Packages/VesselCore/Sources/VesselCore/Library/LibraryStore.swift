import Foundation

/// Persists the game library to `library.json`.
public struct LibraryStore: Sendable {
    public let file: URL

    public init(paths: AppPaths) {
        self.file = paths.libraryFile
    }

    private struct Envelope: Codable {
        var version: Int
        var games: [Game]
    }

    public func load() throws -> [Game] {
        try JSONStore.load(Envelope.self, from: file)?.games ?? []
    }

    public func save(_ games: [Game]) throws {
        try JSONStore.save(Envelope(version: 1, games: games), to: file)
    }

    /// Adds scanned games that are not in the library yet (matching executables case-insensitively).
    public static func merge(existing: [Game], discovered: [Game]) -> (games: [Game], added: [Game]) {
        var known = Set(existing.map { $0.executablePath.lowercased() })
        var knownSteam = Set(existing.compactMap { game in game.steamAppID.map { "\(game.bottleID)-\($0)" } })
        var result = existing
        var added: [Game] = []
        for game in discovered {
            let key = game.executablePath.lowercased()
            if known.contains(key) { continue }
            if let app = game.steamAppID, knownSteam.contains("\(game.bottleID)-\(app)") { continue }
            known.insert(key)
            if let app = game.steamAppID { knownSteam.insert("\(game.bottleID)-\(app)") }
            result.append(game)
            added.append(game)
        }
        return (result, added)
    }
}
