import Foundation

/// All on-disk locations used by VESSEL. Everything is derived from two roots so tests
/// (and UI tests) can redirect the whole app into a temporary folder via `VESSEL_HOME`.
public struct AppPaths: Sendable, Equatable {
    /// Configuration, runtime, logs and metadata. Default: ~/Library/Application Support/VESSEL
    public let configRoot: URL
    /// Where bottles live. Defaults to `configRoot`, user-relocatable in Settings.
    public let dataRoot: URL
    /// Disposable downloads. Default: ~/Library/Caches/VESSEL
    public let cacheRoot: URL

    public init(configRoot: URL, dataRoot: URL? = nil, cacheRoot: URL? = nil) {
        self.configRoot = configRoot
        self.dataRoot = dataRoot ?? configRoot
        self.cacheRoot = cacheRoot ?? configRoot.appendingPathComponent("Caches", isDirectory: true)
    }

    /// Default production paths, honouring the `VESSEL_HOME` override used by tests and CI.
    public static func standard(environment: [String: String] = ProcessInfo.processInfo.environment,
                                dataRootOverride: URL? = nil) -> AppPaths {
        if let home = environment["VESSEL_HOME"], !home.isEmpty {
            let root = URL(fileURLWithPath: home, isDirectory: true)
            return AppPaths(configRoot: root, dataRoot: dataRootOverride ?? root,
                            cacheRoot: root.appendingPathComponent("Caches", isDirectory: true))
        }
        let fm = FileManager.default
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches", isDirectory: true)
        let config = support.appendingPathComponent(AppIdentity.name, isDirectory: true)
        return AppPaths(configRoot: config,
                        dataRoot: dataRootOverride ?? config,
                        cacheRoot: caches.appendingPathComponent(AppIdentity.name, isDirectory: true))
    }

    public var bottlesRoot: URL { dataRoot.appendingPathComponent("Bottles", isDirectory: true) }
    public var runtimeRoot: URL { configRoot.appendingPathComponent("Runtime", isDirectory: true) }
    public var gptkRoot: URL { configRoot.appendingPathComponent("GPTK", isDirectory: true) }
    public var logsRoot: URL { configRoot.appendingPathComponent("Logs", isDirectory: true) }
    public var coversRoot: URL { configRoot.appendingPathComponent("Covers", isDirectory: true) }
    public var downloadsRoot: URL { cacheRoot.appendingPathComponent("Downloads", isDirectory: true) }
    public var libraryFile: URL { configRoot.appendingPathComponent("library.json") }
    public var settingsFile: URL { configRoot.appendingPathComponent("settings.json") }
    public var onboardingFile: URL { configRoot.appendingPathComponent("onboarding.json") }

    public func bottleDirectory(for id: UUID) -> URL {
        bottlesRoot.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    /// Creates every directory that must exist. Safe to call repeatedly.
    public func ensureDirectories(fileManager: FileManager = .default) throws {
        for dir in [configRoot, dataRoot, cacheRoot, bottlesRoot, runtimeRoot, gptkRoot, logsRoot, coversRoot, downloadsRoot] {
            do {
                try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
            } catch {
                throw VesselError.fileSystem("Could not create \(dir.path): \(error.localizedDescription)")
            }
        }
    }
}
