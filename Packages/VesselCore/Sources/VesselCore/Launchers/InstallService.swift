import Foundation

public enum InstallPhase: Sendable, Equatable {
    case downloading(String, DownloadProgress)
    case running(String)
    case scanning
    case done

    public var label: String {
        switch self {
        case .downloading(let name, _): return "Downloading \(name)"
        case .running(let name): return "Running \(name)"
        case .scanning: return "Looking for installed games"
        case .done: return "Done"
        }
    }
}

/// Downloads official installers and runs them (or user-supplied installers) inside a bottle.
public final class InstallService: @unchecked Sendable {
    public let bottles: BottleService
    public let paths: AppPaths
    private let downloader: ResumableDownloader

    public init(bottles: BottleService, paths: AppPaths, downloader: ResumableDownloader = ResumableDownloader()) {
        self.bottles = bottles
        self.paths = paths
        self.downloader = downloader
    }

    var installersDirectory: URL { paths.downloadsRoot.appendingPathComponent("Installers", isDirectory: true) }

    /// Installs an official launcher and returns a library entry for it (when it was found afterwards).
    public func installLauncher(_ launcher: OfficialLauncher, in bottle: Bottle,
                                progress: @escaping @Sendable (InstallPhase) -> Void) async throws -> Game? {
        let destination = installersDirectory.appendingPathComponent(launcher.installerFileName)
        // Vendor installers change over time; always fetch a fresh copy from the vendor.
        try? FileManager.default.removeItem(at: destination)
        let installer = try await downloader.download(from: launcher.installerURL, to: destination) { p in
            progress(.downloading(launcher.name, p))
        }
        progress(.running(launcher.name))
        var settings = GameSettings()
        settings.backend = .wineD3D
        settings.windowMode = .fullscreen
        settings.launchArguments = launcher.installerArguments.joined(separator: " ")
        let process = try await bottles.launch(program: installer, in: bottle, settings: settings,
                                               displayName: "\(launcher.name) installer")
        _ = await process.waitForExitTerminatingOnCancel()
        try Task.checkCancellation()
        try? await bottles.waitForWineserver(bottle, timeout: 20)
        progress(.scanning)
        defer { progress(.done) }
        let location = bottles.store.location(of: bottle)
        guard let exe = launcher.installedURL(in: location), FileManager.default.fileExists(atPath: exe.path) else {
            return nil
        }
        var game = Game(name: launcher.name, bottleID: bottle.id, executablePath: exe.path, source: .launcher)
        game.settings.launchArguments = launcher.launchArguments
        return game
    }

    /// Runs a user's own installer (.exe/.msi) and waits for it to finish.
    public func runInstaller(_ url: URL, in bottle: Bottle, progress: @escaping @Sendable (InstallPhase) -> Void) async throws {
        guard let kind = ProgramKind(url: url), kind == .exe || kind == .msi else {
            throw VesselError.invalidExecutable(url.lastPathComponent)
        }
        progress(.running(url.lastPathComponent))
        var settings = GameSettings()
        settings.backend = .wineD3D
        settings.windowMode = .fullscreen
        let process = try await bottles.launch(program: url, in: bottle, settings: settings,
                                               displayName: "Installer \(url.deletingPathExtension().lastPathComponent)")
        let code = await process.waitForExitTerminatingOnCancel()
        progress(.done)
        // Many installers return non-zero on "reboot required"; only treat obvious crashes as failures.
        if code < 0 || code > 255 {
            throw VesselError.processFailed(command: url.lastPathComponent, exitCode: code, output: "See the installer log.")
        }
    }

    /// Installs a Microsoft runtime package (VC++, DirectX, .NET) into the bottle.
    public func installComponent(_ component: RuntimeComponent, in bottle: Bottle,
                                 progress: @escaping @Sendable (InstallPhase) -> Void) async throws {
        let location = bottles.store.location(of: bottle)
        for step in component.steps {
            try Task.checkCancellation()
            let program: URL
            if let windowsPath = step.runWindowsPath {
                guard let unix = BottleStore.unixPath(forWindowsPath: windowsPath, in: location.directory) else {
                    throw VesselError.executableNotFound(windowsPath)
                }
                program = BottleStore.resolveCaseInsensitive(unix)
            } else if let url = step.url {
                let destination = installersDirectory.appendingPathComponent(step.fileName)
                program = try await downloader.download(from: url, to: destination) { p in
                    progress(.downloading(component.name, p))
                }
            } else {
                continue
            }
            progress(.running(step.fileName))
            let result = try await bottles.runWine([program.path] + step.arguments, in: bottle, timeout: 1800,
                                                   logName: "\(bottle.name) \(component.name)")
            // 3010 = success, reboot required; 1638 = newer version already installed.
            guard [0, 3010, 1638, 5100].contains(result.exitCode) else {
                throw VesselError.processFailed(command: step.fileName, exitCode: result.exitCode,
                                                output: String(result.output.suffix(2000)))
            }
        }
        try? await bottles.waitForWineserver(bottle, timeout: 60)
        progress(.done)
    }
}
