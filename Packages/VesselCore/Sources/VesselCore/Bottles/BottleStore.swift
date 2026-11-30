import Foundation

/// On-disk CRUD for bottles: `Bottles/<uuid>/vessel.json` next to the Wine prefix (`drive_c`, `*.reg`).
/// Wine operations (wineboot, winecfg) live in `BottleService`; this type never spawns processes.
public struct BottleStore: Sendable {
    public static let metadataFileName = "vessel.json"
    public let paths: AppPaths

    public init(paths: AppPaths) {
        self.paths = paths
    }

    public func list() -> [Bottle] {
        let fm = FileManager.default
        guard let dirs = try? fm.contentsOfDirectory(at: paths.bottlesRoot, includingPropertiesForKeys: nil,
                                                     options: [.skipsHiddenFiles]) else { return [] }
        return dirs.compactMap { dir in
            (try? JSONStore.load(Bottle.self, from: dir.appendingPathComponent(Self.metadataFileName))) ?? nil
        }
        .sorted { $0.createdAt < $1.createdAt }
    }

    public func bottle(_ id: UUID) throws -> Bottle {
        let file = paths.bottleDirectory(for: id).appendingPathComponent(Self.metadataFileName)
        guard let bottle = try JSONStore.load(Bottle.self, from: file) else {
            throw VesselError.bottleNotFound(id.uuidString)
        }
        return bottle
    }

    public func location(_ id: UUID) throws -> BottleLocation {
        BottleLocation(bottle: try bottle(id), directory: paths.bottleDirectory(for: id))
    }

    public func location(of bottle: Bottle) -> BottleLocation {
        BottleLocation(bottle: bottle, directory: paths.bottleDirectory(for: bottle.id))
    }

    @discardableResult
    public func create(name: String, windowsVersion: WindowsVersion = .win10) throws -> Bottle {
        let clean = try validatedName(name)
        let bottle = Bottle(name: clean, windowsVersion: windowsVersion)
        let dir = paths.bottleDirectory(for: bottle.id)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            throw VesselError.fileSystem("Could not create the bottle folder: \(error.localizedDescription)")
        }
        try save(bottle)
        return bottle
    }

    public func save(_ bottle: Bottle) throws {
        let dir = paths.bottleDirectory(for: bottle.id)
        try JSONStore.save(bottle, to: dir.appendingPathComponent(Self.metadataFileName))
    }

    @discardableResult
    public func rename(_ id: UUID, to newName: String) throws -> Bottle {
        var bottle = try bottle(id)
        bottle.name = try validatedName(newName, excluding: id)
        try save(bottle)
        return bottle
    }

    @discardableResult
    public func setWindowsVersion(_ id: UUID, _ version: WindowsVersion) throws -> Bottle {
        var bottle = try bottle(id)
        bottle.windowsVersion = version
        try save(bottle)
        return bottle
    }

    public func delete(_ id: UUID) throws {
        let dir = paths.bottleDirectory(for: id)
        guard FileManager.default.fileExists(atPath: dir.path) else { throw VesselError.bottleNotFound(id.uuidString) }
        do {
            try FileManager.default.removeItem(at: dir)
        } catch {
            throw VesselError.fileSystem("Could not delete the bottle: \(error.localizedDescription)")
        }
    }

    /// Copies the entire prefix (APFS clones make this fast and cheap) under a new identity.
    @discardableResult
    public func duplicate(_ id: UUID, name: String? = nil) throws -> Bottle {
        let source = try bottle(id)
        let newName = try validatedName(name ?? uniqueCopyName(for: source.name))
        let copy = Bottle(name: newName, windowsVersion: source.windowsVersion,
                          isInitialized: source.isInitialized, appliedRetinaMode: source.appliedRetinaMode)
        let from = paths.bottleDirectory(for: id)
        let to = paths.bottleDirectory(for: copy.id)
        do {
            try FileManager.default.copyItem(at: from, to: to)
        } catch {
            try? FileManager.default.removeItem(at: to)
            throw VesselError.fileSystem("Could not duplicate the bottle: \(error.localizedDescription)")
        }
        try save(copy)
        return copy
    }

    public func uniqueCopyName(for name: String) -> String {
        let existing = Set(list().map { $0.name.lowercased() })
        var candidate = "\(name) Copy"
        var index = 2
        while existing.contains(candidate.lowercased()) {
            candidate = "\(name) Copy \(index)"
            index += 1
        }
        return String(candidate.prefix(64))
    }

    /// Names must be 1–64 printable characters without path separators, unique (case-insensitive).
    public func validatedName(_ raw: String, excluding: UUID? = nil) throws -> String {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let forbidden = CharacterSet(charactersIn: "/\\:\0").union(.controlCharacters)
        guard !name.isEmpty, name.count <= 64, name.rangeOfCharacter(from: forbidden) == nil,
              name != ".", name != ".." else {
            throw VesselError.invalidName(raw)
        }
        if list().contains(where: { $0.id != excluding && $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            throw VesselError.bottleAlreadyExists(name)
        }
        return name
    }

    /// Converts a Windows path (C:\Games\x.exe) inside this bottle to a Unix path.
    public static func unixPath(forWindowsPath windowsPath: String, in bottleDirectory: URL) -> URL? {
        let trimmed = windowsPath.trimmingCharacters(in: CharacterSet(charactersIn: "\" ").union(.whitespaces))
        guard trimmed.count >= 2, trimmed.dropFirst().first == ":", let letter = trimmed.first?.lowercased() else {
            return nil
        }
        let rest = trimmed.dropFirst(2).replacingOccurrences(of: "\\", with: "/")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let drive: URL
        if letter == "c" {
            drive = bottleDirectory.appendingPathComponent("drive_c", isDirectory: true)
        } else {
            let link = bottleDirectory.appendingPathComponent("dosdevices/\(letter):")
            guard let dest = try? FileManager.default.destinationOfSymbolicLink(atPath: link.path) else { return nil }
            drive = URL(fileURLWithPath: dest, relativeTo: link.deletingLastPathComponent()).standardizedFileURL
        }
        return rest.isEmpty ? drive : drive.appendingPathComponent(rest)
    }

    /// Resolves a path case-insensitively, as Windows would (game files often differ in case).
    public static func resolveCaseInsensitive(_ url: URL) -> URL {
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) { return url }
        var current = URL(fileURLWithPath: "/")
        for component in url.standardizedFileURL.pathComponents.dropFirst() {
            let direct = current.appendingPathComponent(component)
            if fm.fileExists(atPath: direct.path) {
                current = direct
                continue
            }
            guard let match = (try? fm.contentsOfDirectory(atPath: current.path))?
                .first(where: { $0.caseInsensitiveCompare(component) == .orderedSame }) else { return url }
            current = current.appendingPathComponent(match)
        }
        return current
    }
}
