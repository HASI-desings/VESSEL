import Foundation

/// Builds the plain-text report behind “Copy diagnostics”. No personal data beyond paths.
public enum Diagnostics {
    public static func report(paths: AppPaths, runtime: RuntimeManager, bottles: [Bottle], games: [Game],
                              recentLog: String?) -> String {
        let system = SystemCheck.run(volume: paths.dataRoot)
        let info = runtime.info()
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        var lines: [String] = []
        lines.append("\(AppIdentity.name) diagnostics — \(ISO8601DateFormatter().string(from: Date()))")
        lines.append("App: \(appVersion) (\(build))")
        lines.append("macOS: \(system.osVersionString) · Chip: \(system.chipName) · Apple Silicon: \(system.isAppleSilicon)")
        lines.append("Rosetta 2: \(system.rosettaInstalled ? "installed" : "missing") · Free space: \(system.freeDiskGB) GB")
        lines.append("Runtime: \(info?.wineVersionString ?? "not installed") (pinned \(runtime.manifest.version), sha256 \(runtime.manifest.sha256.prefix(16))…)")
        if let gptk = info?.gptk {
            lines.append("Game Porting Toolkit: \(gptk.version) from \(gptk.sourceName) · Wine DLLs: \(gptk.hasWineDLLs)")
        } else {
            lines.append("Game Porting Toolkit: not imported (D3DMetal unavailable, WineD3D fallback)")
        }
        lines.append("Bottles (\(bottles.count)):")
        for bottle in bottles {
            lines.append("  • \(bottle.name) — \(bottle.windowsVersion.displayName), initialized: \(bottle.isInitialized)")
        }
        lines.append("Games (\(games.count)):")
        for game in games {
            let ac = game.antiCheat.isEmpty ? "" : " · anti-cheat: \(game.antiCheat.joined(separator: ","))"
            lines.append("  • \(game.name) — \(game.settings.backend.shortName), \(game.executableURL.lastPathComponent)\(ac)")
        }
        if let recentLog {
            lines.append("")
            lines.append("--- Most recent log (tail) ---")
            lines.append(String(recentLog.suffix(6000)))
        }
        return lines.joined(separator: "\n")
    }
}
