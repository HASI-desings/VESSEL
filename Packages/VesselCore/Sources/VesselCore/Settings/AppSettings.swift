import Foundation

public struct AppSettings: Codable, Equatable, Sendable {
    /// Custom folder for bottles (nil = inside Application Support).
    public var customDataRoot: String?
    public var checkRuntimeUpdates: Bool = true
    public var stopGamesOnQuit: Bool = false
    public var defaultBackend: GraphicsBackend = .d3dMetal
    public var defaultWindowsVersion: WindowsVersion = .win10
    public var useSteamGridDB: Bool = false
    public var reduceMotion: Bool = false
    public var defaultBottleID: UUID?
    /// One-time switch of existing games from exclusive fullscreen to the screen-sized desktop (v1.2).
    public var displayModeMigrated: Bool = false

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case customDataRoot, checkRuntimeUpdates, stopGamesOnQuit, defaultBackend
        case defaultWindowsVersion, useSteamGridDB, reduceMotion, defaultBottleID, displayModeMigrated
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        customDataRoot = try c.decodeIfPresent(String.self, forKey: .customDataRoot)
        checkRuntimeUpdates = try c.decodeIfPresent(Bool.self, forKey: .checkRuntimeUpdates) ?? d.checkRuntimeUpdates
        stopGamesOnQuit = try c.decodeIfPresent(Bool.self, forKey: .stopGamesOnQuit) ?? d.stopGamesOnQuit
        defaultBackend = try c.decodeIfPresent(GraphicsBackend.self, forKey: .defaultBackend) ?? d.defaultBackend
        defaultWindowsVersion = try c.decodeIfPresent(WindowsVersion.self, forKey: .defaultWindowsVersion) ?? d.defaultWindowsVersion
        useSteamGridDB = try c.decodeIfPresent(Bool.self, forKey: .useSteamGridDB) ?? d.useSteamGridDB
        reduceMotion = try c.decodeIfPresent(Bool.self, forKey: .reduceMotion) ?? d.reduceMotion
        defaultBottleID = try c.decodeIfPresent(UUID.self, forKey: .defaultBottleID)
        displayModeMigrated = try c.decodeIfPresent(Bool.self, forKey: .displayModeMigrated) ?? d.displayModeMigrated
    }

    public var dataRootURL: URL? {
        customDataRoot.map { URL(fileURLWithPath: $0, isDirectory: true) }
    }
}

/// Loads and saves `settings.json` (always in the config root, so it can point bottles elsewhere).
public struct SettingsStore: Sendable {
    public let file: URL

    public init(file: URL) {
        self.file = file
    }

    public init(paths: AppPaths) {
        self.file = paths.settingsFile
    }

    public func load() -> AppSettings {
        ((try? JSONStore.load(AppSettings.self, from: file)) ?? nil) ?? AppSettings()
    }

    public func save(_ settings: AppSettings) throws {
        try JSONStore.save(settings, to: file)
    }
}

public enum OnboardingStep: String, Codable, CaseIterable, Sendable, Comparable {
    case welcome, systemCheck, runtime, toolkit, finish

    public var index: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    public static func < (lhs: OnboardingStep, rhs: OnboardingStep) -> Bool { lhs.index < rhs.index }

    public var title: String {
        switch self {
        case .welcome: return "Welcome"
        case .systemCheck: return "System Check"
        case .runtime: return "Wine Runtime"
        case .toolkit: return "Game Porting Toolkit"
        case .finish: return "Ready"
        }
    }
}

/// Persisted onboarding progress so quitting halfway resumes at the same step.
public struct OnboardingState: Codable, Equatable, Sendable {
    public var step: OnboardingStep = .welcome
    public var completed: Bool = false
    public var toolkitSkipped: Bool = false

    public init(step: OnboardingStep = .welcome, completed: Bool = false, toolkitSkipped: Bool = false) {
        self.step = step
        self.completed = completed
        self.toolkitSkipped = toolkitSkipped
    }

    public static func load(_ paths: AppPaths) -> OnboardingState {
        ((try? JSONStore.load(OnboardingState.self, from: paths.onboardingFile)) ?? nil) ?? OnboardingState()
    }

    public func save(_ paths: AppPaths) throws {
        try JSONStore.save(self, to: paths.onboardingFile)
    }
}
