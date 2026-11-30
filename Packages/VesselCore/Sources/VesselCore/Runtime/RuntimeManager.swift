import Foundation

public enum GraphicsBackend: String, Codable, CaseIterable, Sendable, Identifiable {
    case d3dMetal
    case wineD3D

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .d3dMetal: return "D3DMetal (Game Porting Toolkit)"
        case .wineD3D: return "WineD3D (compatibility)"
        }
    }
    public var shortName: String {
        switch self {
        case .d3dMetal: return "D3DMetal"
        case .wineD3D: return "WineD3D"
        }
    }
}

public struct RuntimeInfo: Codable, Sendable, Equatable {
    public var version: String
    public var flavor: String
    public var sha256: String
    public var installedAt: Date
    public var wineVersionString: String?
    public var gptk: GPTKInfo?
}

public enum RuntimeInstallPhase: Sendable, Equatable {
    case downloading(DownloadProgress)
    case verifying
    case extracting
    case validating
    case finished(String)

    public var label: String {
        switch self {
        case .downloading: return "Downloading"
        case .verifying: return "Verifying checksum"
        case .extracting: return "Unpacking"
        case .validating: return "Testing Wine"
        case .finished: return "Ready"
        }
    }
}

/// Owns the Wine runtime on disk.
///
/// Layout: `Runtime/wined3d` is the pristine Wine build; `Runtime/d3dmetal` is an APFS clone
/// of it with Game Porting Toolkit's D3DMetal libraries merged in. Choosing a backend
/// is therefore just choosing which `wine` binary to launch — no file swapping at runtime.
public final class RuntimeManager: @unchecked Sendable {
    public let paths: AppPaths
    public let manifest: RuntimeManifest
    private let downloader: ResumableDownloader

    public init(paths: AppPaths, manifest: RuntimeManifest = .pinned,
                downloader: ResumableDownloader = ResumableDownloader()) {
        self.paths = paths
        self.manifest = manifest
        self.downloader = downloader
    }

    public var baseDirectory: URL { paths.runtimeRoot.appendingPathComponent("wined3d", isDirectory: true) }
    public var metalDirectory: URL { paths.runtimeRoot.appendingPathComponent("d3dmetal", isDirectory: true) }
    public var infoFile: URL { paths.runtimeRoot.appendingPathComponent("runtime.json") }
    public var archiveURL: URL { paths.downloadsRoot.appendingPathComponent(manifest.archiveFileName) }

    private let cacheLock = NSLock()
    private var cachedInfo: RuntimeInfo??

    /// Installed runtime metadata, cached in memory (views query this on every render).
    public func info() -> RuntimeInfo? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let cachedInfo { return cachedInfo }
        let loaded = (try? JSONStore.load(RuntimeInfo.self, from: infoFile)) ?? nil
        cachedInfo = .some(loaded)
        return loaded
    }

    private func store(_ info: RuntimeInfo?) throws {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let info {
            try JSONStore.save(info, to: infoFile)
        } else if FileManager.default.fileExists(atPath: infoFile.path) {
            try? FileManager.default.removeItem(at: infoFile)
        }
        cachedInfo = .some(info)
    }

    public var isInstalled: Bool {
        info() != nil && Self.locateWine(in: baseDirectory) != nil
    }

    public var isGPTKInstalled: Bool {
        info()?.gptk != nil && Self.locateWine(in: metalDirectory) != nil
    }

    public var hasPartialDownload: Bool {
        FileManager.default.fileExists(atPath: ResumableDownloader.partURL(for: archiveURL).path)
    }

    /// Picks the binary for a backend; D3DMetal silently falls back to WineD3D until GPTK is imported.
    public func wineBinary(for backend: GraphicsBackend) throws -> URL {
        let preferred = backend == .d3dMetal && isGPTKInstalled ? metalDirectory : baseDirectory
        guard let binary = Self.locateWine(in: preferred) else { throw VesselError.runtimeNotInstalled }
        return binary
    }

    public func effectiveBackend(for requested: GraphicsBackend) -> GraphicsBackend {
        requested == .d3dMetal && !isGPTKInstalled ? .wineD3D : requested
    }

    public func wineserverBinary(for backend: GraphicsBackend) throws -> URL {
        let wine = try wineBinary(for: backend)
        let server = wine.deletingLastPathComponent().appendingPathComponent("wineserver")
        guard FileManager.default.isExecutableFile(atPath: server.path) else {
            throw VesselError.runtimeBroken("wineserver is missing")
        }
        return server
    }

    /// `bin/wine` on modern (WoW64) builds; older builds shipped `wine64` for 64-bit programs.
    public static func locateWine(in runtime: URL) -> URL? {
        let bin = runtime.appendingPathComponent("bin", isDirectory: true)
        for name in ["wine", "wine64"] {
            let candidate = bin.appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: candidate.path) { return candidate }
        }
        return nil
    }

    // MARK: - Install

    public func install(progress: @escaping @Sendable (RuntimeInstallPhase) -> Void) async throws {
        try paths.ensureDirectories()
        let archive = try await downloader.download(from: manifest.url, to: archiveURL,
                                                    expectedSize: manifest.sizeBytes) { p in
            progress(.downloading(p))
        }
        try Task.checkCancellation()
        progress(.verifying)
        try Checksum.verify(archive, expected: manifest.sha256)

        progress(.extracting)
        let staging = paths.runtimeRoot.appendingPathComponent(".staging-\(UUID().uuidString)", isDirectory: true)
        let fm = FileManager.default
        defer { try? fm.removeItem(at: staging) }
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        } catch {
            throw VesselError.fileSystem("Could not create \(staging.path)")
        }
        let tar = try await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/tar"),
                                              arguments: ["-xJf", archive.path, "-C", staging.path],
                                              timeout: 900)
        guard tar.succeeded else { throw VesselError.extractionFailed(String(tar.output.suffix(300))) }
        try Task.checkCancellation()

        guard let wineRoot = Self.findWineRoot(in: staging) else {
            throw VesselError.extractionFailed("No Wine installation was found inside the archive.")
        }
        do {
            if fm.fileExists(atPath: baseDirectory.path) { try fm.removeItem(at: baseDirectory) }
            if fm.fileExists(atPath: metalDirectory.path) { try fm.removeItem(at: metalDirectory) }
            try fm.moveItem(at: wineRoot, to: baseDirectory)
        } catch {
            throw VesselError.fileSystem("Could not install the runtime: \(error.localizedDescription)")
        }
        await FileOps.removeQuarantine(baseDirectory)

        progress(.validating)
        let version = try await wineVersion(at: baseDirectory)
        let previousGPTK = info()?.gptk
        let newInfo = RuntimeInfo(version: manifest.version, flavor: manifest.flavor, sha256: manifest.sha256,
                                  installedAt: Date(), wineVersionString: version, gptk: nil)
        try store(newInfo)
        try? fm.removeItem(at: archive) // keep the cache small; the runtime itself is what matters

        // Re-apply a previously imported toolkit onto the fresh runtime.
        if let previousGPTK, fm.fileExists(atPath: GPTKImporter.libraryDirectory(paths).path) {
            try buildMetalRuntime(gptk: previousGPTK)
        }
        progress(.finished(version))
    }

    /// Locates `…/Wine Stable.app/Contents/Resources/wine` (or a bare `wine` tree).
    static func findWineRoot(in staging: URL) -> URL? {
        if locateWine(in: staging) != nil { return staging }
        for candidate in FileOps.findDirectories(named: "wine", under: staging, maxDepth: 5)
        where locateWine(in: candidate) != nil {
            return candidate
        }
        return nil
    }

    public func wineVersion(at runtime: URL) async throws -> String {
        guard let wine = Self.locateWine(in: runtime) else { throw VesselError.runtimeNotInstalled }
        let result = try await ProcessRunner.run(wine, arguments: ["--version"], timeout: 120)
        let text = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard result.succeeded, let line = text.split(separator: "\n").last(where: { $0.hasPrefix("wine") }) else {
            throw VesselError.runtimeBroken("`wine --version` failed (exit \(result.exitCode)): \(text.suffix(200))")
        }
        return String(line)
    }

    // MARK: - Game Porting Toolkit

    /// Clones the pristine runtime and merges the imported D3DMetal libraries into it.
    public func buildMetalRuntime(gptk: GPTKInfo) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: baseDirectory.path) else { throw VesselError.runtimeNotInstalled }
        let lib = GPTKImporter.libraryDirectory(paths)
        guard fm.fileExists(atPath: lib.path) else { throw VesselError.gptkNotFound("Import it again from Settings.") }
        let staging = paths.runtimeRoot.appendingPathComponent(".metal-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.copyItem(at: baseDirectory, to: staging) // APFS clone: near-zero extra space
            try FileOps.merge(lib, into: staging.appendingPathComponent("lib", isDirectory: true))
            if fm.fileExists(atPath: metalDirectory.path) { try fm.removeItem(at: metalDirectory) }
            try fm.moveItem(at: staging, to: metalDirectory)
        } catch {
            try? fm.removeItem(at: staging)
            throw VesselError.fileSystem("Could not apply Game Porting Toolkit: \(error.localizedDescription)")
        }
        guard var current = info() else { throw VesselError.runtimeNotInstalled }
        current.gptk = gptk
        try store(current)
    }

    public func removeRuntime() throws {
        let fm = FileManager.default
        try store(nil)
        for url in [baseDirectory, metalDirectory] where fm.fileExists(atPath: url.path) {
            do { try fm.removeItem(at: url) } catch {
                throw VesselError.fileSystem("Could not remove \(url.lastPathComponent).")
            }
        }
    }

    // MARK: - Update check

    public struct UpdateInfo: Sendable, Equatable {
        public let latestStableTag: String?
        public let isNewer: Bool
    }

    /// Informational only: VESSEL never installs unpinned binaries automatically.
    public func checkForUpdate() async throws -> UpdateInfo {
        guard let api = RuntimeManifest.releasesAPI else { return UpdateInfo(latestStableTag: nil, isNewer: false) }
        var request = URLRequest(url: api)
        request.setValue(AppIdentity.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw VesselError.httpStatus(http.statusCode, api)
        }
        struct Release: Decodable {
            struct Asset: Decodable { let name: String }
            let tag_name: String
            let assets: [Asset]
        }
        let releases = try JSONDecoder().decode([Release].self, from: data)
        let stable = releases.first { $0.assets.contains { $0.name.hasPrefix("wine-\(manifest.flavor)-") } }
        let tag = stable?.tag_name
        return UpdateInfo(latestStableTag: tag,
                          isNewer: tag.map { Self.compareVersions($0, manifest.version) == .orderedDescending } ?? false)
    }

    /// Compares "11.0_1" style versions numerically.
    public static func compareVersions(_ lhs: String, _ rhs: String) -> ComparisonResult {
        func parts(_ s: String) -> [Int] {
            s.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        }
        let a = parts(lhs), b = parts(rhs)
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x < y ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }
}
