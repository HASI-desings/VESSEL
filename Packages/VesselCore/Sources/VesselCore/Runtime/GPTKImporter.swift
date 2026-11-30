import Foundation

public struct GPTKInfo: Codable, Sendable, Equatable {
    public var version: String
    public var importedAt: Date
    public var sourceName: String
    public var hasWineDLLs: Bool
}

/// Imports Apple's Game Porting Toolkit (D3DMetal) from the user's own download.
///
/// VESSEL never ships these files. The user downloads the toolkit from developer.apple.com
/// and hands us either the `.dmg` or a folder; we locate `redist/lib`, validate it and copy it.
public struct GPTKImporter: Sendable {
    public let paths: AppPaths

    public init(paths: AppPaths) {
        self.paths = paths
    }

    public static func libraryDirectory(_ paths: AppPaths) -> URL {
        paths.gptkRoot.appendingPathComponent("lib", isDirectory: true)
    }

    public static let downloadPage = URL(string: "https://developer.apple.com/games/game-porting-toolkit/")
    public static let downloadsPortal = URL(string: "https://developer.apple.com/download/all/?q=game%20porting%20toolkit")

    /// Imports from a `.dmg` or a folder and returns validated metadata.
    public func importToolkit(from source: URL) async throws -> GPTKInfo {
        let fm = FileManager.default
        guard fm.fileExists(atPath: source.path) else { throw VesselError.gptkNotFound("\(source.path) does not exist.") }
        if source.pathExtension.lowercased() == "dmg" {
            return try await withMountedImage(source) { mount in
                try await importFromFolder(mount, sourceName: source.deletingPathExtension().lastPathComponent, nestedDepth: 0)
            }
        }
        return try await importFromFolder(source, sourceName: source.lastPathComponent, nestedDepth: 0)
    }

    private func importFromFolder(_ folder: URL, sourceName: String, nestedDepth: Int) async throws -> GPTKInfo {
        if let lib = Self.locateLibrary(in: folder) {
            let validation = try Self.validate(library: lib)
            try copyLibrary(lib)
            let info = GPTKInfo(version: Self.versionGuess(from: sourceName),
                                importedAt: Date(), sourceName: sourceName,
                                hasWineDLLs: validation.hasWineDLLs)
            try JSONStore.save(info, to: paths.gptkRoot.appendingPathComponent("gptk.json"))
            return info
        }
        // The toolkit download sometimes wraps the "Evaluation environment" image in another .dmg.
        if nestedDepth < 2 {
            for nested in Self.nestedDiskImages(in: folder) {
                if let info = try? await withMountedImage(nested, body: { mount in
                    try await importFromFolder(mount, sourceName: nested.deletingPathExtension().lastPathComponent,
                                               nestedDepth: nestedDepth + 1)
                }) {
                    return info
                }
            }
        }
        throw VesselError.gptkNotFound("No D3DMetal.framework was found in “\(folder.lastPathComponent)”.")
    }

    /// Finds the `lib` directory that contains `external/D3DMetal.framework`.
    public static func locateLibrary(in root: URL) -> URL? {
        let frameworks = FileOps.findDirectories(named: "D3DMetal.framework", under: root, maxDepth: 7)
        for framework in frameworks {
            let external = framework.deletingLastPathComponent()
            if external.lastPathComponent == "external" {
                return external.deletingLastPathComponent()
            }
        }
        return nil
    }

    public struct Validation: Sendable, Equatable {
        public let hasWineDLLs: Bool
    }

    public static func validate(library lib: URL) throws -> Validation {
        let fm = FileManager.default
        let framework = lib.appendingPathComponent("external/D3DMetal.framework", isDirectory: true)
        let candidates = [framework.appendingPathComponent("D3DMetal"),
                          framework.appendingPathComponent("Versions/A/D3DMetal"),
                          framework.appendingPathComponent("Versions/Current/D3DMetal")]
        guard let binary = candidates.first(where: { fm.fileExists(atPath: $0.path) }) else {
            throw VesselError.gptkInvalid("D3DMetal.framework has no D3DMetal binary.")
        }
        guard isMachO(binary) else {
            throw VesselError.gptkInvalid("D3DMetal is not a valid macOS library.")
        }
        let shared = lib.appendingPathComponent("external/libd3dshared.dylib")
        guard fm.fileExists(atPath: shared.path), isMachO(shared) else {
            throw VesselError.gptkInvalid("libd3dshared.dylib is missing.")
        }
        let windows = lib.appendingPathComponent("wine/x86_64-windows", isDirectory: true)
        let hasDLLs = ["d3d11.dll", "dxgi.dll"].allSatisfy {
            fm.fileExists(atPath: windows.appendingPathComponent($0).path)
        }
        return Validation(hasWineDLLs: hasDLLs)
    }

    /// Checks the Mach-O / universal binary magic number.
    public static func isMachO(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 4), data.count == 4 else { return false }
        let bytes = [UInt8](data)
        let magics: [[UInt8]] = [
            [0xCF, 0xFA, 0xED, 0xFE], // MH_MAGIC_64 (little endian)
            [0xCE, 0xFA, 0xED, 0xFE], // MH_MAGIC
            [0xCA, 0xFE, 0xBA, 0xBE], // FAT_MAGIC
            [0xCA, 0xFE, 0xBA, 0xBF]  // FAT_MAGIC_64
        ]
        return magics.contains(bytes)
    }

    static func versionGuess(from name: String) -> String {
        let pattern = #"(\d+(?:\.\d+)+)"#
        if let range = name.range(of: pattern, options: .regularExpression) {
            return String(name[range])
        }
        return "unknown"
    }

    static func nestedDiskImages(in folder: URL) -> [URL] {
        guard let items = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else {
            return []
        }
        return items.filter { $0.pathExtension.lowercased() == "dmg" }
    }

    private func copyLibrary(_ lib: URL) throws {
        let fm = FileManager.default
        let destination = Self.libraryDirectory(paths)
        let staging = paths.gptkRoot.appendingPathComponent(".lib-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: paths.gptkRoot, withIntermediateDirectories: true)
            try fm.copyItem(at: lib, to: staging)
            if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
            try fm.moveItem(at: staging, to: destination)
        } catch {
            try? fm.removeItem(at: staging)
            throw VesselError.fileSystem("Could not copy Game Porting Toolkit: \(error.localizedDescription)")
        }
    }

    // MARK: - Disk images

    private func withMountedImage<T>(_ image: URL, body: (URL) async throws -> T) async throws -> T {
        let mountPoint = FileManager.default.temporaryDirectory
            .appendingPathComponent("vessel-gptk-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)
        } catch {
            throw VesselError.diskImageMountFailed("Could not create a mount point.")
        }
        let hdiutil = URL(fileURLWithPath: "/usr/bin/hdiutil")
        let attach = try await ProcessRunner.run(
            hdiutil,
            arguments: ["attach", "-nobrowse", "-readonly", "-noautoopen", "-noverify", "-mountpoint", mountPoint.path, image.path],
            timeout: 300)
        guard attach.succeeded else {
            try? FileManager.default.removeItem(at: mountPoint)
            throw VesselError.diskImageMountFailed(String(attach.output.suffix(300)))
        }
        do {
            let value = try await body(mountPoint)
            await detach(mountPoint, hdiutil: hdiutil)
            return value
        } catch {
            await detach(mountPoint, hdiutil: hdiutil)
            throw error
        }
    }

    private func detach(_ mountPoint: URL, hdiutil: URL) async {
        let first = try? await ProcessRunner.run(hdiutil, arguments: ["detach", mountPoint.path], timeout: 120)
        if first?.succeeded != true {
            _ = try? await ProcessRunner.run(hdiutil, arguments: ["detach", "-force", mountPoint.path], timeout: 120)
        }
        try? FileManager.default.removeItem(at: mountPoint)
    }
}
