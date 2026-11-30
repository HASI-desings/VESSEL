import Foundation

public enum BottleTool: String, CaseIterable, Sendable, Identifiable {
    case winecfg, regedit, commandPrompt, taskManager, uninstaller, control, explorer

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .winecfg: return "Wine Configuration"
        case .regedit: return "Registry Editor"
        case .commandPrompt: return "Command Prompt"
        case .taskManager: return "Task Manager"
        case .uninstaller: return "Uninstall Programs"
        case .control: return "Control Panel"
        case .explorer: return "Windows Explorer"
        }
    }
    public var arguments: [String] {
        switch self {
        case .winecfg: return ["winecfg"]
        case .regedit: return ["regedit"]
        case .commandPrompt: return ["start", "cmd.exe"]
        case .taskManager: return ["taskmgr"]
        case .uninstaller: return ["uninstaller"]
        case .control: return ["control"]
        case .explorer: return ["explorer"]
        }
    }
    public var symbol: String {
        switch self {
        case .winecfg: return "slider.horizontal.3"
        case .regedit: return "list.bullet.indent"
        case .commandPrompt: return "terminal"
        case .taskManager: return "waveform.path.ecg"
        case .uninstaller: return "trash.square"
        case .control: return "switch.2"
        case .explorer: return "folder"
        }
    }
}

/// Every operation that runs Wine against a bottle.
public final class BottleService: @unchecked Sendable {
    public let runtime: RuntimeManager
    public let store: BottleStore
    public let logs: LogManager
    public let tracker: ProcessTracker
    private let hostEnvironment: [String: String]

    public init(runtime: RuntimeManager, store: BottleStore, logs: LogManager,
                tracker: ProcessTracker = .shared,
                hostEnvironment: [String: String] = ProcessInfo.processInfo.environment) {
        self.runtime = runtime
        self.store = store
        self.logs = logs
        self.tracker = tracker
        self.hostEnvironment = hostEnvironment
    }

    // MARK: Short-lived commands

    /// Runs a Wine command to completion (tools, wineboot, reg). Output goes to a log file.
    @discardableResult
    public func runWine(_ arguments: [String], in bottle: Bottle, backend: GraphicsBackend = .wineD3D,
                        timeout: TimeInterval = 600, logName: String? = nil,
                        extraEnvironment: [String: String] = [:]) async throws -> ProcessResult {
        let wine = try runtime.wineBinary(for: backend)
        let location = store.location(of: bottle)
        var env = LaunchEnvironment.wineEnvironment(wine: wine, prefix: location.directory,
                                                    host: hostEnvironment, backend: runtime.effectiveBackend(for: backend))
        env.merge(extraEnvironment) { _, new in new }
        let config = LaunchConfiguration(executable: wine, arguments: arguments, environment: env, workingDirectory: nil)
        let log = try logs.createLog(for: logName ?? "\(bottle.name) \(arguments.first ?? "wine")",
                                     header: header(bottle: bottle, backend: backend), commandLine: config.commandLine)
        return try await ProcessRunner.run(wine, arguments: arguments, environment: env,
                                           currentDirectory: location.directory, timeout: timeout, logFile: log)
    }

    /// Creates the Wine prefix (`wineboot --init`) and applies the bottle's Windows version.
    @discardableResult
    public func initialize(_ bottle: Bottle) async throws -> Bottle {
        let boot = try await runWine(["wineboot", "--init"], in: bottle, timeout: 900, logName: "\(bottle.name) setup")
        guard boot.succeeded else {
            throw VesselError.processFailed(command: "wineboot --init", exitCode: boot.exitCode,
                                            output: String(boot.output.suffix(2000)))
        }
        try await waitForWineserver(bottle)
        var updated = bottle
        updated.isInitialized = true
        try store.save(updated)
        try await applyWindowsVersion(updated)
        return updated
    }

    public func applyWindowsVersion(_ bottle: Bottle) async throws {
        let result = try await runWine(["winecfg", "-v", bottle.windowsVersion.wineName], in: bottle,
                                       timeout: 180, logName: "\(bottle.name) windows-version")
        guard result.succeeded else {
            throw VesselError.processFailed(command: "winecfg -v", exitCode: result.exitCode,
                                            output: String(result.output.suffix(2000)))
        }
        try await waitForWineserver(bottle)
    }

    public func applyRetina(_ enabled: Bool, to bottle: Bottle) async throws -> Bottle {
        let result = try await runWine(["reg", "add", #"HKCU\Software\Wine\Mac Driver"#, "/v", "RetinaMode",
                                        "/t", "REG_SZ", "/d", enabled ? "y" : "n", "/f"],
                                       in: bottle, timeout: 120, logName: "\(bottle.name) retina")
        guard result.succeeded else {
            throw VesselError.processFailed(command: "reg add RetinaMode", exitCode: result.exitCode,
                                            output: String(result.output.suffix(1000)))
        }
        var updated = bottle
        updated.appliedRetinaMode = enabled
        try store.save(updated)
        return updated
    }

    /// Waits (bounded) for the bottle's wineserver to exit so registry changes are flushed.
    public func waitForWineserver(_ bottle: Bottle, timeout: TimeInterval = 120) async throws {
        let server = try runtime.wineserverBinary(for: .wineD3D)
        let env = LaunchEnvironment.wineEnvironment(wine: try runtime.wineBinary(for: .wineD3D),
                                                    prefix: store.location(of: bottle).directory,
                                                    host: hostEnvironment, backend: .wineD3D)
        do {
            _ = try await ProcessRunner.run(server, arguments: ["-w"], environment: env, timeout: timeout)
        } catch VesselError.processTimedOut {
            // A program is still running in the bottle; that's fine for our purposes.
        }
    }

    // MARK: Long-running programs

    /// Starts a program (game, launcher, installer or tool) without waiting for it.
    public func launch(program: URL, in bottle: Bottle, settings: GameSettings,
                       displayName: String, gameID: UUID? = nil,
                       screenResolution: String? = nil) async throws -> WineProcess {
        guard FileManager.default.fileExists(atPath: program.path) else {
            throw VesselError.executableNotFound(program.path)
        }
        guard ProgramKind(url: program) != nil else { throw VesselError.invalidExecutable(program.lastPathComponent) }
        let backend = runtime.effectiveBackend(for: settings.backend)
        let wine = try runtime.wineBinary(for: backend)
        if bottle.appliedRetinaMode != settings.retinaMode {
            _ = try await applyRetina(settings.retinaMode, to: bottle)
        }
        let location = store.location(of: bottle)
        if backend == .dxvk {
            try await runtime.ensureDXVK()
            try runtime.deployDXVK(into: location.directory)
        }
        let config = LaunchEnvironment.build(wine: wine, prefix: location.directory, program: program,
                                             settings: settings, effectiveBackend: backend,
                                             host: hostEnvironment, screenResolution: screenResolution)
        var meta = header(bottle: bottle, backend: backend)
        meta["Requested backend"] = settings.backend.shortName
        meta["Program"] = program.path
        meta["Environment"] = config.environment
            .filter { !["HOME", "USER", "LOGNAME", "PATH", "TMPDIR", "SHELL"].contains($0.key) }
            .map { "\($0.key)=\($0.value)" }.sorted().joined(separator: " ")
        return try await start(config, name: displayName, bottle: bottle, gameID: gameID, header: meta)
    }

    public func openTool(_ tool: BottleTool, in bottle: Bottle) async throws -> WineProcess {
        let wine = try runtime.wineBinary(for: .wineD3D)
        let env = LaunchEnvironment.wineEnvironment(wine: wine, prefix: store.location(of: bottle).directory,
                                                    host: hostEnvironment, backend: .wineD3D)
        let config = LaunchConfiguration(executable: wine, arguments: tool.arguments, environment: env,
                                         workingDirectory: store.location(of: bottle).driveC)
        return try await start(config, name: "\(bottle.name) \(tool.title)", bottle: bottle, gameID: nil,
                               header: header(bottle: bottle, backend: .wineD3D))
    }

    private func start(_ config: LaunchConfiguration, name: String, bottle: Bottle, gameID: UUID?,
                       header: [String: String]) async throws -> WineProcess {
        let log = try logs.createLog(for: name, header: header, commandLine: config.commandLine)
        let process = try WineProcess(name: name, bottleID: bottle.id, gameID: gameID, logURL: log, configuration: config)
        try process.start()
        await tracker.register(process)
        let tracker = self.tracker
        Task.detached {
            _ = await process.waitForExit()
            await tracker.remove(process.id)
        }
        return process
    }

    // MARK: Cleanup

    public func kill(_ bottle: Bottle) async {
        for process in await tracker.processes(forBottle: bottle.id) { process.terminate() }
        guard let server = try? runtime.wineserverBinary(for: .wineD3D),
              let wine = try? runtime.wineBinary(for: .wineD3D) else { return }
        let env = LaunchEnvironment.wineEnvironment(wine: wine, prefix: store.location(of: bottle).directory,
                                                    host: hostEnvironment, backend: .wineD3D)
        _ = try? await ProcessRunner.run(server, arguments: ["-k"], environment: env, timeout: 30)
    }

    /// Stops every Wine process: tracked ones, each bottle's wineserver, then stragglers.
    public func killAll() async {
        await tracker.terminateAll()
        for bottle in store.list() { await kill(bottle) }
        let pkill = URL(fileURLWithPath: "/usr/bin/pkill")
        for name in ["wineserver", "wine64-preloader", "wine-preloader"] {
            _ = try? await ProcessRunner.run(pkill, arguments: ["-x", name], timeout: 15)
        }
    }

    /// Wipes the prefix (keeping VESSEL's metadata) and re-creates it from scratch.
    @discardableResult
    public func reset(_ bottle: Bottle) async throws -> Bottle {
        await kill(bottle)
        let dir = store.location(of: bottle).directory
        let fm = FileManager.default
        let items = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        for item in items where item.lastPathComponent != BottleStore.metadataFileName {
            do { try fm.removeItem(at: item) } catch {
                throw VesselError.fileSystem("Could not reset \(item.lastPathComponent): \(error.localizedDescription)")
            }
        }
        var fresh = bottle
        fresh.isInitialized = false
        fresh.appliedRetinaMode = nil
        try store.save(fresh)
        return try await initialize(fresh)
    }

    private func header(bottle: Bottle, backend: GraphicsBackend) -> [String: String] {
        let info = runtime.info()
        return [
            "App": "\(AppIdentity.name) \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")",
            "Date": ISO8601DateFormatter().string(from: Date()),
            "macOS": ProcessInfo.processInfo.operatingSystemVersionString,
            "Bottle": "\(bottle.name) (\(bottle.windowsVersion.displayName))",
            "Runtime": info?.wineVersionString ?? info?.version ?? "not installed",
            "Backend": runtime.effectiveBackend(for: backend).shortName,
            "Game Porting Toolkit": info?.gptk.map { "\($0.version) (\($0.sourceName))" } ?? "not imported"
        ]
    }
}
