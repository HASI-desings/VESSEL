import Foundation

public enum CheckStatus: String, Codable, Sendable {
    case passed, warning, failed
}

public struct SystemCheckItem: Identifiable, Sendable, Equatable {
    public enum Kind: String, Sendable, CaseIterable {
        case chip, operatingSystem, rosetta, diskSpace
    }
    public var id: Kind { kind }
    public let kind: Kind
    public let title: String
    public let detail: String
    public let status: CheckStatus
}

public struct SystemReport: Sendable, Equatable {
    public let chipName: String
    public let isAppleSilicon: Bool
    public let osVersion: OperatingSystemVersion
    public let rosettaInstalled: Bool
    public let freeDiskBytes: Int64

    public static let minimumFreeGB = 20

    public init(chipName: String, isAppleSilicon: Bool, osVersion: OperatingSystemVersion,
                rosettaInstalled: Bool, freeDiskBytes: Int64) {
        self.chipName = chipName
        self.isAppleSilicon = isAppleSilicon
        self.osVersion = osVersion
        self.rosettaInstalled = rosettaInstalled
        self.freeDiskBytes = freeDiskBytes
    }

    public var osVersionString: String {
        "\(osVersion.majorVersion).\(osVersion.minorVersion).\(osVersion.patchVersion)"
    }
    public var freeDiskGB: Int { Int(freeDiskBytes / 1_000_000_000) }
    public var osSupported: Bool { osVersion.majorVersion >= 14 }

    /// Intel Macs and old macOS are hard blockers. Rosetta and disk space can be fixed.
    public var hasBlocker: Bool { !isAppleSilicon || !osSupported }
    public var canContinue: Bool { !hasBlocker && rosettaInstalled }

    public var items: [SystemCheckItem] {
        [
            SystemCheckItem(kind: .chip, title: "Apple Silicon",
                            detail: isAppleSilicon ? chipName : "\(chipName) — Intel Macs are not supported",
                            status: isAppleSilicon ? .passed : .failed),
            SystemCheckItem(kind: .operatingSystem, title: "macOS 14 or newer",
                            detail: "macOS \(osVersionString)",
                            status: osSupported ? .passed : .failed),
            SystemCheckItem(kind: .rosetta, title: "Rosetta 2",
                            detail: rosettaInstalled ? "Installed" : "Required to run Windows x86 code",
                            status: rosettaInstalled ? .passed : .warning),
            SystemCheckItem(kind: .diskSpace, title: "Free disk space",
                            detail: "\(freeDiskGB) GB available · \(Self.minimumFreeGB) GB recommended",
                            status: freeDiskGB >= Self.minimumFreeGB ? .passed : .warning)
        ]
    }
}

public enum SystemCheck {
    public static func run(volume: URL = FileManager.default.homeDirectoryForCurrentUser) -> SystemReport {
        SystemReport(chipName: chipName(),
                     isAppleSilicon: isAppleSiliconHardware(),
                     osVersion: ProcessInfo.processInfo.operatingSystemVersion,
                     rosettaInstalled: isRosettaInstalled(),
                     freeDiskBytes: freeDiskSpace(at: volume))
    }

    /// True on Apple Silicon even when this process itself runs translated under Rosetta.
    public static func isAppleSiliconHardware() -> Bool {
        if sysctlInt("hw.optional.arm64") == 1 { return true }
        if sysctlInt("sysctl.proc_translated") == 1 { return true }
        #if arch(arm64)
        return true
        #else
        return false
        #endif
    }

    public static func chipName() -> String {
        if let brand = sysctlString("machdep.cpu.brand_string"), !brand.isEmpty { return brand }
        return isAppleSiliconHardware() ? "Apple Silicon" : "Intel"
    }

    public static func isRosettaInstalled(fileManager: FileManager = .default) -> Bool {
        // The Rosetta runtime lives here once installed; oahd is its daemon.
        fileManager.fileExists(atPath: "/Library/Apple/usr/share/rosetta/rosetta")
            || fileManager.fileExists(atPath: "/usr/libexec/rosetta/oahd")
    }

    public static func freeDiskSpace(at url: URL) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey,
                                                       .volumeAvailableCapacityKey])
        if let important = values?.volumeAvailableCapacityForImportantUsage, important > 0 { return important }
        if let plain = values?.volumeAvailableCapacity { return Int64(plain) }
        return 0
    }

    static func sysctlInt(_ name: String) -> Int32? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return value
    }

    static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }
}

public enum RosettaInstaller {
    /// Installs Rosetta 2 via softwareupdate. Falls back to an administrator prompt when needed.
    public static func install() async throws {
        let softwareUpdate = URL(fileURLWithPath: "/usr/sbin/softwareupdate")
        let direct = try await ProcessRunner.run(softwareUpdate,
                                                 arguments: ["--install-rosetta", "--agree-to-license"],
                                                 timeout: 900)
        if direct.succeeded, SystemCheck.isRosettaInstalled() { return }

        let script = "do shell script \"/usr/sbin/softwareupdate --install-rosetta --agree-to-license\" with administrator privileges"
        let elevated = try await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/osascript"),
                                                   arguments: ["-e", script], timeout: 900)
        guard elevated.succeeded, SystemCheck.isRosettaInstalled() else {
            let tail = String((elevated.output.isEmpty ? direct.output : elevated.output).suffix(300))
            throw VesselError.rosettaInstallFailed(tail.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}
