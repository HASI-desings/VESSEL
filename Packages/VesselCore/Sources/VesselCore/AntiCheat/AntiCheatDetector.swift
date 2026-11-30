import Foundation

public struct AntiCheatSystem: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let vendor: String
    /// Lower-cased file or folder names that identify the system.
    public let signatures: [String]
    /// Lower-cased substrings matched against file names (for versioned drivers, e.g. "atvi-randgrid").
    public let fragments: [String]
    public let isKernelLevel: Bool

    public var explanation: String {
        let level = isKernelLevel
            ? "\(name) is a kernel-level anti-cheat. It cannot run under Wine, so online and competitive modes will refuse to start."
            : "\(name) usually blocks Wine/translation layers, so online modes protected by it will likely fail."
        return level + " Single-player or story modes that don't use \(name) may still work — VESSEL won't stop you from trying."
    }
}

public struct AntiCheatReport: Sendable, Equatable {
    public let detected: [AntiCheatSystem]
    public let scannedFiles: Int
    public var isClean: Bool { detected.isEmpty }
    public var summary: String {
        detected.isEmpty ? "No anti-cheat detected" : detected.map(\.name).joined(separator: ", ")
    }
}

public enum AntiCheatDetector {
    public static let systems: [AntiCheatSystem] = [
        AntiCheatSystem(id: "eac", name: "Easy Anti-Cheat", vendor: "Epic Games",
                        signatures: ["easyanticheat", "easyanticheat.exe", "easyanticheat_x64.dll", "easyanticheat_x86.dll",
                                     "easyanticheat_eos_setup.exe", "start_protected_game.exe", "easyanticheat_eos.sys"],
                        fragments: ["easyanticheat"], isKernelLevel: true),
        AntiCheatSystem(id: "battleye", name: "BattlEye", vendor: "BattlEye Innovations",
                        signatures: ["battleye", "beservice.exe", "beservice_x64.exe", "beclient.dll", "beclient_x64.dll",
                                     "bedaisy.sys", "belauncher.exe"],
                        fragments: ["battleye"], isKernelLevel: true),
        AntiCheatSystem(id: "ricochet", name: "Ricochet", vendor: "Activision",
                        signatures: ["randgrid.sys", "ricochet"],
                        fragments: ["atvi-randgrid", "ricochet"], isKernelLevel: true),
        AntiCheatSystem(id: "vanguard", name: "Riot Vanguard", vendor: "Riot Games",
                        signatures: ["vgk.sys", "vgc.exe", "vgtray.exe", "riot vanguard", "vanguard"],
                        fragments: ["riot vanguard"], isKernelLevel: true),
        AntiCheatSystem(id: "javelin", name: "EA Javelin", vendor: "Electronic Arts",
                        signatures: ["eaanticheat", "eaanticheat.gameservicelauncher.exe", "eaanticheat.installer.exe",
                                     "eaanticheat.gameservice.exe"],
                        fragments: ["eaanticheat"], isKernelLevel: true),
        AntiCheatSystem(id: "punkbuster", name: "PunkBuster", vendor: "Even Balance",
                        signatures: ["pnkbstra.exe", "pnkbstrb.exe", "pbsvc.exe", "punkbuster", "pbcl.dll"],
                        fragments: ["pnkbstr"], isKernelLevel: false),
        AntiCheatSystem(id: "gameguard", name: "nProtect GameGuard", vendor: "INCA Internet",
                        signatures: ["gameguard", "gamemon.des", "gameguard.des", "npggnt.des"],
                        fragments: ["gameguard"], isKernelLevel: true),
        AntiCheatSystem(id: "xigncode", name: "XIGNCODE3", vendor: "Wellbia",
                        signatures: ["xigncode", "x3.xem", "xhunter1.sys", "xcorona_x64.xem"],
                        fragments: ["xigncode", "xhunter"], isKernelLevel: true),
        AntiCheatSystem(id: "denuvo-ac", name: "Denuvo Anti-Cheat", vendor: "Irdeto",
                        signatures: ["denuvo-anti-cheat.sys", "denuvo-anti-cheat-update-service.exe", "denuvo anti-cheat"],
                        fragments: ["denuvo-anti-cheat"], isKernelLevel: true),
        AntiCheatSystem(id: "faceit", name: "FACEIT", vendor: "FACEIT",
                        signatures: ["faceit.sys", "faceitservice.exe", "faceit"],
                        fragments: ["faceitservice"], isKernelLevel: true),
        AntiCheatSystem(id: "mhyprot", name: "HoYoverse mhyprot", vendor: "HoYoverse",
                        signatures: ["mhyprot2.sys", "mhyprot3.sys", "mhypbase.dll"],
                        fragments: ["mhyprot"], isKernelLevel: true),
        AntiCheatSystem(id: "ace", name: "Tencent ACE", vendor: "Tencent",
                        signatures: ["ace-base.sys", "acebase.dll", "anticheatexpert", "sguard64.exe"],
                        fragments: ["anticheatexpert", "ace-base"], isKernelLevel: true)
    ]

    public static func system(id: String) -> AntiCheatSystem? {
        systems.first { $0.id == id }
    }

    /// Scans file and folder names (never contents) to a bounded depth. Fast enough for huge games.
    public static func scan(_ folder: URL, maxDepth: Int = 6, maxEntries: Int = 60_000) -> AntiCheatReport {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: folder, includingPropertiesForKeys: nil,
                                             options: [.skipsPackageDescendants]) else {
            return AntiCheatReport(detected: [], scannedFiles: 0)
        }
        let baseDepth = folder.standardizedFileURL.pathComponents.count
        var found = Set<String>()
        var count = 0
        for case let url as URL in enumerator {
            count += 1
            if count > maxEntries { break }
            if url.standardizedFileURL.pathComponents.count - baseDepth > maxDepth {
                enumerator.skipDescendants()
                continue
            }
            let name = url.lastPathComponent.lowercased()
            for system in systems where !found.contains(system.id) {
                if system.signatures.contains(name) || system.fragments.contains(where: { name.contains($0) }) {
                    found.insert(system.id)
                }
            }
            if found.count == systems.count { break }
        }
        return AntiCheatReport(detected: systems.filter { found.contains($0.id) }, scannedFiles: count)
    }
}
