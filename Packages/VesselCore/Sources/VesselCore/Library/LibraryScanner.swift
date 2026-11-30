import Foundation

/// Discovers installed games inside a bottle: Steam app manifests and Start Menu shortcuts.
public struct LibraryScanner: Sendable {
    public init() {}

    public func scan(_ location: BottleLocation) -> [Game] {
        var games = steamGames(in: location)
        let steamFolders = Set(games.map { $0.installFolder.path.lowercased() })
        for game in startMenuGames(in: location)
        where !steamFolders.contains(where: { game.executablePath.lowercased().hasPrefix($0) }) {
            games.append(game)
        }
        return games
    }

    // MARK: Steam

    public func steamRoots(in location: BottleLocation) -> [URL] {
        let candidates = ["Program Files (x86)/Steam", "Program Files/Steam"]
            .map { location.driveC.appendingPathComponent($0, isDirectory: true) }
        return candidates.filter { FileManager.default.fileExists(atPath: $0.appendingPathComponent("steamapps").path) }
    }

    public func steamLibraries(in location: BottleLocation) -> [URL] {
        var libraries: [URL] = []
        for root in steamRoots(in: location) {
            libraries.append(root)
            let vdf = root.appendingPathComponent("steamapps/libraryfolders.vdf")
            if let text = try? String(contentsOf: vdf, encoding: .utf8),
               let paths = try? SteamAppManifest.libraryPaths(fromLibraryFolders: text) {
                for path in paths {
                    if let url = BottleStore.unixPath(forWindowsPath: path, in: location.directory) {
                        libraries.append(url)
                    }
                }
            }
        }
        var seen = Set<String>()
        return libraries.filter { seen.insert($0.standardizedFileURL.path.lowercased()).inserted }
    }

    public func steamGames(in location: BottleLocation) -> [Game] {
        let fm = FileManager.default
        var games: [Game] = []
        for library in steamLibraries(in: location) {
            let steamapps = library.appendingPathComponent("steamapps", isDirectory: true)
            guard let files = try? fm.contentsOfDirectory(at: steamapps, includingPropertiesForKeys: nil) else { continue }
            for file in files where file.lastPathComponent.hasPrefix("appmanifest_") && file.pathExtension == "acf" {
                guard let text = try? String(contentsOf: file, encoding: .utf8),
                      let manifest = try? SteamAppManifest.parse(text),
                      manifest.isGame, manifest.isFullyInstalled else { continue }
                let folder = BottleStore.resolveCaseInsensitive(
                    steamapps.appendingPathComponent("common/\(manifest.installDir)", isDirectory: true))
                guard let exe = ExecutableRanker.best(in: folder, gameName: manifest.name) else { continue }
                games.append(Game(name: manifest.name, bottleID: location.bottle.id, executablePath: exe.path,
                                  source: .steam, steamAppID: manifest.appID))
            }
        }
        return games
    }

    // MARK: Start Menu

    static let ignoredShortcutWords = ["uninstall", "unins", "readme", "read me", "help", "manual", "website",
                                       "support", "license", "eula", "documentation", "release notes", "register",
                                       "remove", "repair", "web site", "faq"]

    public func startMenuFolders(in location: BottleLocation) -> [URL] {
        var folders = [location.driveC.appendingPathComponent("ProgramData/Microsoft/Windows/Start Menu/Programs", isDirectory: true)]
        let users = location.driveC.appendingPathComponent("users", isDirectory: true)
        if let names = try? FileManager.default.contentsOfDirectory(atPath: users.path) {
            for name in names {
                folders.append(users.appendingPathComponent("\(name)/AppData/Roaming/Microsoft/Windows/Start Menu/Programs", isDirectory: true))
            }
        }
        return folders.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    public func startMenuGames(in location: BottleLocation) -> [Game] {
        var games: [Game] = []
        var seen = Set<String>()
        for folder in startMenuFolders(in: location) {
            guard let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in enumerator where url.pathExtension.lowercased() == "lnk" {
                let title = url.deletingPathExtension().lastPathComponent
                let lowerTitle = title.lowercased()
                if Self.ignoredShortcutWords.contains(where: { lowerTitle.contains($0) }) { continue }
                guard let link = try? ShellLink.parse(contentsOf: url), let target = link.targetPath,
                      target.lowercased().hasSuffix(".exe"),
                      let unix = BottleStore.unixPath(forWindowsPath: target, in: location.directory) else { continue }
                let resolved = BottleStore.resolveCaseInsensitive(unix)
                guard FileManager.default.fileExists(atPath: resolved.path) else { continue }
                let exeName = resolved.deletingPathExtension().lastPathComponent.lowercased()
                if ExecutableRanker.helperWords.contains(where: { exeName.contains($0) }) { continue }
                // Wine's own utilities are not games.
                if resolved.path.lowercased().contains("/windows/system32/") { continue }
                guard seen.insert(resolved.path.lowercased()).inserted else { continue }
                var game = Game(name: title, bottleID: location.bottle.id, executablePath: resolved.path, source: .startMenu)
                if let args = link.arguments, !args.isEmpty { game.settings.launchArguments = args }
                if Launchers.all.contains(where: { $0.matches(executable: resolved) }) { game.source = .launcher }
                games.append(game)
            }
        }
        return games
    }
}
