import AppKit
import SwiftUI
import VesselCore

/// Root view model. Owns the core services and publishes UI state. All mutation happens on the main actor;
/// long-running work runs in tasks that report progress back here.
@MainActor
final class AppModel: ObservableObject {
    enum Section: String, CaseIterable, Identifiable {
        case library, bottles, logs
        var id: String { rawValue }
        var title: String {
            switch self {
            case .library: return "Library"
            case .bottles: return "Bottles"
            case .logs: return "Logs"
            }
        }
        var symbol: String {
            switch self {
            case .library: return "square.grid.2x2.fill"
            case .bottles: return "flask.fill"
            case .logs: return "text.alignleft"
            }
        }
    }

    struct Activity: Identifiable, Equatable {
        let id = UUID()
        var title: String
        var detail: String
        var progress: Double?
        var cancellable: Bool
    }

    struct Presented: Identifiable, Equatable {
        let id = UUID()
        var message: String
        var suggestion: String?
        var logURL: URL?
    }

    // Navigation & presentation
    @Published var section: Section = .library
    @Published var selectedGameID: UUID?
    @Published var selectedBottleID: UUID?
    @Published var showAddGame = false
    @Published var showNewBottle = false
    @Published var pendingDrop: URL?
    @Published var activity: Activity?
    @Published var presentedError: Presented?
    @Published var toast: String?

    // Data
    @Published private(set) var paths: AppPaths
    @Published var settings: AppSettings
    @Published var onboarding: OnboardingState
    @Published private(set) var system: SystemReport
    @Published private(set) var bottles: [Bottle] = []
    @Published private(set) var games: [Game] = []
    @Published private(set) var runningGames: Set<UUID> = []
    @Published private(set) var runtimeInfo: RuntimeInfo?
    @Published private(set) var runtimeUpdateTag: String?

    // Onboarding progress
    @Published var runtimePhase: RuntimeInstallPhase?
    @Published var runtimeError: Presented?
    @Published var rosettaInstalling = false
    @Published var toolkitImporting = false
    @Published var toolkitError: Presented?

    private(set) var runtime: RuntimeManager
    private(set) var bottleStore: BottleStore
    private(set) var bottleService: BottleService
    private(set) var installer: InstallService
    private(set) var library: LibraryStore
    private(set) var artwork: ArtworkService
    private(set) var logs: LogManager
    private var activityTask: Task<Void, Never>?
    private var runtimeTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    init(environment: [String: String] = ProcessInfo.processInfo.environment,
         arguments: [String] = ProcessInfo.processInfo.arguments) {
        let base = AppPaths.standard(environment: environment)
        let settings = SettingsStore(paths: base).load()
        let paths = AppPaths.standard(environment: environment, dataRootOverride: settings.dataRootURL)
        try? paths.ensureDirectories()
        self.paths = paths
        self.settings = settings
        var onboarding = OnboardingState.load(paths)
        if arguments.contains("-VESSELResetOnboarding") { onboarding = OnboardingState() }
        if arguments.contains("-VESSELSkipOnboarding") { onboarding.completed = true }
        self.onboarding = onboarding
        self.system = SystemCheck.run(volume: paths.dataRoot)
        let runtime = RuntimeManager(paths: paths)
        let store = BottleStore(paths: paths)
        let logs = LogManager(paths: paths)
        let service = BottleService(runtime: runtime, store: store, logs: logs)
        self.runtime = runtime
        self.bottleStore = store
        self.logs = logs
        self.bottleService = service
        self.installer = InstallService(bottles: service, paths: paths)
        self.library = LibraryStore(paths: paths)
        self.artwork = ArtworkService(paths: paths)
        reload()
        migrateDisplayModeIfNeeded()
    }

    /// v1.2: exclusive fullscreen often shows a black or partly drawn picture under Wine on macOS,
    /// so existing games move once to the screen-sized "Fullscreen window" mode.
    private func migrateDisplayModeIfNeeded() {
        guard !settings.displayModeMigrated else { return }
        let migrated = games.map { game -> Game in
            var updated = game
            if updated.settings.windowMode == .fullscreen { updated.settings.windowMode = .desktop }
            return updated
        }
        if migrated != games {
            do {
                try library.save(migrated)
                games = migrated
            } catch {
                return
            }
        }
        settings.displayModeMigrated = true
        saveSettings()
    }

    private func configureServices() {
        runtime = RuntimeManager(paths: paths)
        bottleStore = BottleStore(paths: paths)
        logs = LogManager(paths: paths)
        bottleService = BottleService(runtime: runtime, store: bottleStore, logs: logs)
        installer = InstallService(bottles: bottleService, paths: paths)
        library = LibraryStore(paths: paths)
        artwork = ArtworkService(paths: paths)
    }

    // MARK: - Loading

    func reload() {
        bottles = bottleStore.list()
        do {
            games = try library.load()
        } catch {
            present(error)
        }
        runtimeInfo = runtime.info()
        if let selected = selectedBottleID, !bottles.contains(where: { $0.id == selected }) { selectedBottleID = nil }
        if selectedBottleID == nil { selectedBottleID = bottles.first?.id }
    }

    func refreshSystem() {
        system = SystemCheck.run(volume: paths.dataRoot)
    }

    var isRuntimeInstalled: Bool { runtimeInfo != nil && runtime.isInstalled }
    var isToolkitInstalled: Bool { runtime.isGPTKInstalled }
    var defaultBottle: Bottle? {
        bottles.first { $0.id == settings.defaultBottleID } ?? bottles.first
    }
    func game(_ id: UUID?) -> Game? { games.first { $0.id == id } }
    func bottle(_ id: UUID?) -> Bottle? { bottles.first { $0.id == id } }

    var steamGridDBKey: String {
        get { Keychain.get(Keychain.steamGridDBAccount) ?? "" }
        set {
            objectWillChange.send()
            Keychain.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), for: Keychain.steamGridDBAccount)
        }
    }

    // MARK: - Feedback

    func present(_ error: Error, logURL: URL? = nil) {
        if error is CancellationError || (error as? VesselError) == .downloadCancelled { return }
        let described = VesselError.describe(error)
        presentedError = Presented(message: described.message, suggestion: described.suggestion, logURL: logURL)
    }

    func showToast(_ text: String) {
        toastTask?.cancel()
        withAnimation(Theme.spring) { toast = text }
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(Theme.spring) { self.toast = nil }
        }
    }

    /// Runs a long task with the activity HUD (progress + cancel).
    func perform(_ title: String, cancellable: Bool = true, _ operation: @escaping @MainActor () async throws -> Void) {
        guard activity == nil else {
            showToast("Please wait for “\(activity?.title ?? "the current task")” to finish.")
            return
        }
        withAnimation(Theme.spring) {
            activity = Activity(title: title, detail: "Starting…", progress: nil, cancellable: cancellable)
        }
        activityTask = Task {
            do {
                try await operation()
            } catch {
                present(error)
            }
            withAnimation(Theme.spring) { self.activity = nil }
            activityTask = nil
            reload()
        }
    }

    func cancelActivity() {
        activityTask?.cancel()
    }

    func report(_ detail: String, progress: Double? = nil) {
        activity?.detail = detail
        activity?.progress = progress
    }

    nonisolated func installReporter() -> @Sendable (InstallPhase) -> Void {
        { phase in
            Task { @MainActor in
                switch phase {
                case .downloading(let name, let p):
                    let total = p.totalBytes.map { " of \($0.byteString)" } ?? ""
                    self.report("Downloading \(name) — \(p.receivedBytes.byteString)\(total)", progress: p.fraction)
                default:
                    self.report(phase.label)
                }
            }
        }
    }

    // MARK: - Settings

    func saveSettings() {
        do {
            try SettingsStore(paths: AppPaths.standard()).save(settings)
        } catch {
            present(error)
        }
    }

    func saveOnboarding() {
        try? onboarding.save(paths)
    }

    // MARK: - Onboarding

    func goToOnboardingStep(_ step: OnboardingStep) {
        withAnimation(Theme.spring) { onboarding.step = step }
        saveOnboarding()
    }

    func installRosetta() {
        rosettaInstalling = true
        Task {
            do {
                try await RosettaInstaller.install()
                showToast("Rosetta 2 installed")
            } catch {
                present(error)
            }
            rosettaInstalling = false
            refreshSystem()
        }
    }

    func installRuntime() {
        guard runtimeTask == nil else { return }
        runtimeError = nil
        runtimePhase = .downloading(DownloadProgress(receivedBytes: 0, totalBytes: runtime.manifest.sizeBytes, bytesPerSecond: 0))
        let runtime = self.runtime
        runtimeTask = Task {
            do {
                try await runtime.install { phase in
                    Task { @MainActor in self.runtimePhase = phase }
                }
                runtimeInfo = runtime.info()
            } catch {
                let described = VesselError.describe(error)
                runtimeError = Presented(message: described.message, suggestion: described.suggestion)
                runtimePhase = nil
            }
            runtimeTask = nil
        }
    }

    func cancelRuntimeInstall() {
        runtimeTask?.cancel()
    }

    var hasPartialRuntimeDownload: Bool { runtime.hasPartialDownload }
    var hasBundledRuntime: Bool { runtime.hasBundledRuntime }
    let isUITesting = ProcessInfo.processInfo.environment["VESSEL_UITEST"] == "1"

    func importToolkit(from url: URL) {
        toolkitImporting = true
        toolkitError = nil
        let paths = self.paths
        let runtime = self.runtime
        Task {
            do {
                let info = try await GPTKImporter(paths: paths).importToolkit(from: url)
                try runtime.buildMetalRuntime(gptk: info)
                runtimeInfo = runtime.info()
                showToast("Game Porting Toolkit \(info.version) imported — D3DMetal enabled")
            } catch {
                let described = VesselError.describe(error)
                toolkitError = Presented(message: described.message, suggestion: described.suggestion)
            }
            toolkitImporting = false
        }
    }

    func finishOnboarding() {
        withAnimation(Theme.spring) {
            onboarding.completed = true
            onboarding.step = .finish
        }
        saveOnboarding()
        if bottles.isEmpty {
            createBottle(name: "Main", windowsVersion: settings.defaultWindowsVersion, makeDefault: true)
        }
        checkForRuntimeUpdate()
    }

    func checkForRuntimeUpdate(force: Bool = false) {
        guard force || settings.checkRuntimeUpdates else { return }
        let runtime = self.runtime
        Task {
            do {
                let info = try await runtime.checkForUpdate()
                runtimeUpdateTag = info.isNewer ? info.latestStableTag : nil
                if force { showToast(info.isNewer ? "Wine \(info.latestStableTag ?? "") is available" : "Your Wine runtime is up to date") }
            } catch {
                if force { present(error) }
            }
        }
    }

    // MARK: - Bottles

    func createBottle(name: String, windowsVersion: WindowsVersion, makeDefault: Bool = false) {
        perform("Creating bottle “\(name)”", cancellable: false) {
            guard self.isRuntimeInstalled else { throw VesselError.runtimeNotInstalled }
            let bottle = try self.bottleStore.create(name: name, windowsVersion: windowsVersion)
            self.reload()
            self.selectedBottleID = bottle.id
            if makeDefault || self.settings.defaultBottleID == nil {
                self.settings.defaultBottleID = bottle.id
                self.saveSettings()
            }
            self.report("Initialising Windows (wineboot) — this takes a minute the first time")
            try await self.bottleService.initialize(bottle)
            self.showToast("Bottle “\(bottle.name)” is ready")
        }
    }

    func finishSetup(_ bottle: Bottle) {
        perform("Setting up “\(bottle.name)”", cancellable: false) {
            self.report("Initialising Windows (wineboot)")
            try await self.bottleService.initialize(bottle)
        }
    }

    func renameBottle(_ bottle: Bottle, to name: String) {
        do {
            try bottleStore.rename(bottle.id, to: name)
            reload()
        } catch {
            present(error)
        }
    }

    func duplicateBottle(_ bottle: Bottle) {
        perform("Duplicating “\(bottle.name)”", cancellable: false) {
            await self.bottleService.kill(bottle)
            let copy = try self.bottleStore.duplicate(bottle.id)
            self.selectedBottleID = copy.id
            self.showToast("Created “\(copy.name)”")
        }
    }

    func deleteBottle(_ bottle: Bottle) {
        perform("Deleting “\(bottle.name)”", cancellable: false) {
            await self.bottleService.kill(bottle)
            try self.bottleStore.delete(bottle.id)
            let remaining = self.games.filter { $0.bottleID != bottle.id }
            for game in self.games where game.bottleID == bottle.id { self.artwork.removeCovers(for: game.id) }
            try self.library.save(remaining)
            if self.settings.defaultBottleID == bottle.id {
                self.settings.defaultBottleID = nil
                self.saveSettings()
            }
        }
    }

    func setWindowsVersion(_ version: WindowsVersion, for bottle: Bottle) {
        perform("Switching to \(version.displayName)", cancellable: false) {
            let updated = try self.bottleStore.setWindowsVersion(bottle.id, version)
            if updated.isInitialized { try await self.bottleService.applyWindowsVersion(updated) }
        }
    }

    func resetBottle(_ bottle: Bottle) {
        perform("Resetting “\(bottle.name)”", cancellable: false) {
            self.report("Removing the Windows environment and creating a fresh one")
            try await self.bottleService.reset(bottle)
            self.showToast("“\(bottle.name)” was reset")
        }
    }

    func openTool(_ tool: BottleTool, in bottle: Bottle) {
        Task {
            do {
                _ = try await bottleService.openTool(tool, in: bottle)
            } catch {
                present(error)
            }
        }
    }

    func openDriveC(_ bottle: Bottle) {
        let drive = bottleStore.location(of: bottle).driveC
        if FileManager.default.fileExists(atPath: drive.path) {
            NSWorkspace.shared.open(drive)
        } else {
            present(VesselError.bottleNotFound(bottle.name))
        }
    }

    func installComponent(_ component: RuntimeComponent, in bottle: Bottle) {
        let reporter = installReporter()
        perform("Installing \(component.name)") {
            try await self.installer.installComponent(component, in: bottle, progress: reporter)
            self.showToast("\(component.name) installed in “\(bottle.name)”")
        }
    }

    func killAll() {
        Task {
            await bottleService.killAll()
            runningGames.removeAll()
            showToast("All Wine processes stopped")
        }
    }

    // MARK: - Games

    func targetBottle(_ id: UUID?) throws -> Bottle {
        if let bottle = bottle(id) ?? defaultBottle {
            guard bottle.isInitialized else { throw VesselError.runtimeBroken("The bottle “\(bottle.name)” is not set up yet. Open Bottles and click “Finish Setup”.") }
            return bottle
        }
        throw VesselError.bottleNotFound("Main")
    }

    func installLauncher(_ launcher: OfficialLauncher, bottleID: UUID?) {
        let reporter = installReporter()
        perform("Installing \(launcher.name)") {
            let bottle = try self.targetBottle(bottleID)
            if let entry = try await self.installer.installLauncher(launcher, in: bottle, progress: reporter) {
                self.addGames([entry])
                self.showToast("\(launcher.name) installed — sign in and install your games")
            } else {
                self.showToast("\(launcher.name) installer finished. Scanning for games…")
            }
            self.scan(bottle, silent: true)
        }
    }

    func runInstaller(_ url: URL, bottleID: UUID?) {
        let reporter = installReporter()
        perform("Running \(url.lastPathComponent)") {
            let bottle = try self.targetBottle(bottleID)
            try await self.installer.runInstaller(url, in: bottle, progress: reporter)
            let added = self.scan(bottle, silent: true)
            self.showToast(added > 0 ? "Installed — \(added) new game\(added == 1 ? "" : "s") added" : "Installer finished")
        }
    }

    /// Adds a program (inside or outside the bottle) to the library.
    func addGame(executable: URL, name: String?, bottleID: UUID?, source: GameSource = .manual) {
        do {
            let bottle = try targetBottle(bottleID)
            guard ProgramKind(url: executable) != nil else { throw VesselError.invalidExecutable(executable.lastPathComponent) }
            let title = (name?.isEmpty == false ? name : nil) ?? Self.prettyName(for: executable)
            var game = Game(name: title, bottleID: bottle.id, executablePath: executable.path, source: source)
            game.settings.backend = settings.defaultBackend
            addGames([game])
            selectedGameID = games.first { $0.executablePath == executable.path }?.id
        } catch {
            present(error)
        }
    }

    static func prettyName(for executable: URL) -> String {
        let folder = executable.deletingLastPathComponent().lastPathComponent
        let stem = executable.deletingPathExtension().lastPathComponent
        let generic = ["bin", "binaries", "win64", "x64", "game", "release", "retail", "shipping"]
        if !generic.contains(folder.lowercased()), folder.count > 2 { return folder }
        return stem.replacingOccurrences(of: "-Win64-Shipping", with: "").replacingOccurrences(of: "_", with: " ")
    }

    func addGames(_ newGames: [Game]) {
        var withAntiCheat = newGames
        for index in withAntiCheat.indices {
            let report = AntiCheatDetector.scan(withAntiCheat[index].installFolder)
            withAntiCheat[index].antiCheat = report.detected.map(\.id)
            if withAntiCheat[index].settings.backend != settings.defaultBackend, withAntiCheat[index].source != .launcher {
                withAntiCheat[index].settings.backend = settings.defaultBackend
            }
        }
        let merged = LibraryStore.merge(existing: games, discovered: withAntiCheat)
        persist(merged.games)
    }

    @discardableResult
    func scan(_ bottle: Bottle, silent: Bool = false) -> Int {
        let found = LibraryScanner().scan(bottleStore.location(of: bottle))
        let before = games.count
        addGames(found)
        let added = games.count - before
        if !silent { showToast(added == 0 ? "No new games found in “\(bottle.name)”" : "Found \(added) new game\(added == 1 ? "" : "s")") }
        return added
    }

    func scanAllBottles() {
        var total = 0
        for bottle in bottles where bottle.isInitialized { total += scan(bottle, silent: true) }
        showToast(total == 0 ? "Library is up to date" : "Found \(total) new game\(total == 1 ? "" : "s")")
    }

    func update(_ game: Game) {
        var all = games
        guard let index = all.firstIndex(where: { $0.id == game.id }) else { return }
        all[index] = game
        persist(all)
    }

    func remove(_ game: Game) {
        artwork.removeCovers(for: game.id)
        if selectedGameID == game.id { selectedGameID = nil }
        persist(games.filter { $0.id != game.id })
    }

    func rescanAntiCheat(_ game: Game) {
        var updated = game
        updated.antiCheat = AntiCheatDetector.scan(game.installFolder).detected.map(\.id)
        update(updated)
        showToast(updated.antiCheat.isEmpty ? "No anti-cheat detected" : "Anti-cheat detected")
    }

    private func persist(_ all: [Game]) {
        do {
            try library.save(all)
            games = all
        } catch {
            present(error)
        }
    }

    func isRunning(_ game: Game) -> Bool { runningGames.contains(game.id) }

    func play(_ game: Game) {
        guard !runningGames.contains(game.id) else {
            present(VesselError.gameAlreadyRunning(game.name))
            return
        }
        guard let bottle = bottle(game.bottleID) else {
            present(VesselError.bottleNotFound(game.name))
            return
        }
        runningGames.insert(game.id)
        Task {
            do {
                let process = try await bottleService.launch(program: game.executableURL, in: bottle,
                                                              settings: game.settings, displayName: game.name,
                                                              gameID: game.id,
                                                              screenResolution: Self.screenResolution(retina: game.settings.retinaMode))
                if var current = self.game(game.id) {
                    current.lastPlayed = Date()
                    update(current)
                }
                let code = await process.waitForExit()
                let elapsed = Date().timeIntervalSince(process.startedAt)
                runningGames.remove(game.id)
                if var current = self.game(game.id) {
                    current.totalPlaySeconds += elapsed
                    update(current)
                }
                if code != 0, elapsed < 20 {
                    presentedError = Presented(
                        message: "“\(game.name)” closed after \(Int(elapsed)) seconds (exit code \(code)).",
                        suggestion: "Open the log to see what happened. Try a different graphics backend in the game's settings (DXVK or D3DMetal), or install Visual C++ and DirectX runtimes for its bottle.",
                        logURL: process.logURL)
                }
            } catch {
                runningGames.remove(game.id)
                present(error)
            }
            reload()
        }
    }

    /// The main display's size in the pixels Wine will see (Retina mode → physical pixels).
    static func screenResolution(retina: Bool) -> String? {
        guard let screen = NSScreen.main else { return nil }
        let scale = retina ? screen.backingScaleFactor : 1
        return "\(Int(screen.frame.width * scale))x\(Int(screen.frame.height * scale))"
    }

    func stop(_ game: Game) {
        Task {
            for process in await bottleService.tracker.processes(forGame: game.id) { process.terminate() }
        }
    }

    func setCover(_ game: Game, from url: URL) {
        do {
            let path = try artwork.importCover(from: url, for: game.id)
            var updated = game
            if let old = updated.coverImagePath, old.hasPrefix(paths.coversRoot.path) {
                try? FileManager.default.removeItem(atPath: old)
                CoverCache.shared.invalidate(old)
            }
            updated.coverImagePath = path.path
            update(updated)
        } catch {
            present(error)
        }
    }

    func fetchCover(_ game: Game) {
        let key = steamGridDBKey
        let artwork = self.artwork
        perform("Finding artwork for \(game.name)") {
            let url = try await artwork.fetchCover(for: game, apiKey: key)
            guard var updated = self.game(game.id) else { return }
            if let old = updated.coverImagePath { CoverCache.shared.invalidate(old) }
            CoverCache.shared.invalidate(url.path)
            updated.coverImagePath = url.path
            self.update(updated)
        }
    }

    // MARK: - Drag & drop

    func handleDrop(_ urls: [URL]) -> Bool {
        guard let url = urls.first(where: { ProgramKind(url: $0) != nil }) else {
            if let folder = urls.first(where: { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }) {
                importFolder(folder, bottleID: nil)
                return true
            }
            showToast("Drop a Windows .exe, .msi or a game folder")
            return false
        }
        if ProgramKind(url: url) == .msi {
            runInstaller(url, bottleID: nil)
        } else {
            pendingDrop = url
        }
        return true
    }

    /// Imports a game folder the user owns: picks the best executable automatically.
    func importFolder(_ folder: URL, bottleID: UUID?, executable: URL? = nil, name: String? = nil) {
        let exe = executable ?? ExecutableRanker.best(in: folder, gameName: folder.lastPathComponent)
        guard let exe else {
            present(VesselError.executableNotFound("\(folder.lastPathComponent) (no .exe found)"))
            return
        }
        addGame(executable: exe, name: name ?? folder.lastPathComponent, bottleID: bottleID, source: .folderImport)
    }

    // MARK: - Logs & diagnostics

    func diagnostics() -> String {
        let latest = logs.list().first.map { logs.read($0.url, limit: 8000) }
        return Diagnostics.report(paths: paths, runtime: runtime, bottles: bottles, games: games, recentLog: latest)
    }

    func copyDiagnostics() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(diagnostics(), forType: .string)
        showToast("Diagnostics copied to the clipboard")
    }

    // MARK: - Maintenance

    var cacheSize: Int64 { FileOps.directorySize(paths.cacheRoot) }

    func clearCache() {
        let fm = FileManager.default
        let items = (try? fm.contentsOfDirectory(at: paths.cacheRoot, includingPropertiesForKeys: nil)) ?? []
        for item in items { try? fm.removeItem(at: item) }
        try? paths.ensureDirectories()
        showToast("Cache cleared")
        objectWillChange.send()
    }

    func reinstallRuntime() {
        do {
            try runtime.removeRuntime()
        } catch {
            present(error)
            return
        }
        runtimeInfo = nil
        onboarding.completed = false
        onboarding.step = .runtime
        saveOnboarding()
    }

    func changeStorageLocation(to folder: URL) {
        let target = folder.appendingPathComponent(AppIdentity.name, isDirectory: true)
        perform("Moving bottles", cancellable: false) {
            await self.bottleService.killAll()
            let fm = FileManager.default
            let newPaths = AppPaths(configRoot: self.paths.configRoot, dataRoot: target, cacheRoot: self.paths.cacheRoot)
            try fm.createDirectory(at: target, withIntermediateDirectories: true)
            let oldBottles = self.paths.bottlesRoot
            if fm.fileExists(atPath: oldBottles.path), oldBottles.standardizedFileURL != newPaths.bottlesRoot.standardizedFileURL {
                if fm.fileExists(atPath: newPaths.bottlesRoot.path) {
                    throw VesselError.fileSystem("\(newPaths.bottlesRoot.path) already exists. Choose an empty folder.")
                }
                self.report("Copying bottles to \(target.path)")
                let source = oldBottles
                let destination = newPaths.bottlesRoot
                try await Task.detached { try FileManager.default.moveItem(at: source, to: destination) }.value
            }
            // Rewrite game paths that pointed into the old bottles folder.
            let oldPrefix = oldBottles.path
            let moved = self.games.map { game -> Game in
                var updated = game
                if updated.executablePath.hasPrefix(oldPrefix) {
                    updated.executablePath = newPaths.bottlesRoot.path + updated.executablePath.dropFirst(oldPrefix.count)
                }
                return updated
            }
            self.settings.customDataRoot = target.path
            self.saveSettings()
            self.paths = newPaths
            try newPaths.ensureDirectories()
            self.configureServices()
            try self.library.save(moved)
            self.showToast("Bottles now live in \(target.path)")
        }
    }

    func uninstallEverything() {
        perform("Removing all \(AppIdentity.name) data", cancellable: false) {
            await self.bottleService.killAll()
            let fm = FileManager.default
            for url in [self.paths.bottlesRoot, self.paths.cacheRoot, self.paths.configRoot] where fm.fileExists(atPath: url.path) {
                try? fm.removeItem(at: url)
            }
            Keychain.set(nil, for: Keychain.steamGridDBAccount)
            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
            NSApp.terminate(nil)
        }
    }

    // MARK: - Quit

    func prepareForTermination() async {
        if settings.stopGamesOnQuit { await bottleService.killAll() }
        activityTask?.cancel()
        runtimeTask?.cancel()
    }
}
