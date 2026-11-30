import Foundation

public enum WindowsVersion: String, Codable, CaseIterable, Sendable, Identifiable {
    case win11, win10, win81, win8, win7, winxp

    public var id: String { rawValue }
    /// Value passed to `winecfg -v`.
    public var wineName: String { rawValue }
    public var displayName: String {
        switch self {
        case .win11: return "Windows 11"
        case .win10: return "Windows 10"
        case .win81: return "Windows 8.1"
        case .win8: return "Windows 8"
        case .win7: return "Windows 7"
        case .winxp: return "Windows XP"
        }
    }
}

public struct Bottle: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var windowsVersion: WindowsVersion
    public var createdAt: Date
    public var isInitialized: Bool
    /// Last Retina value written to the registry, so launches skip redundant `reg add` calls.
    public var appliedRetinaMode: Bool?

    public init(id: UUID = UUID(), name: String, windowsVersion: WindowsVersion = .win10,
                createdAt: Date = Date(), isInitialized: Bool = false, appliedRetinaMode: Bool? = nil) {
        self.id = id
        self.name = name
        self.windowsVersion = windowsVersion
        self.createdAt = createdAt
        self.isInitialized = isInitialized
        self.appliedRetinaMode = appliedRetinaMode
    }
}

/// A bottle plus the directory that holds its Wine prefix.
public struct BottleLocation: Sendable, Hashable {
    public let bottle: Bottle
    public let directory: URL

    public var driveC: URL { directory.appendingPathComponent("drive_c", isDirectory: true) }
    public var metadataFile: URL { directory.appendingPathComponent(BottleStore.metadataFileName) }
}
