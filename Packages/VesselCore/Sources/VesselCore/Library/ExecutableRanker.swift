import Foundation

public struct ExecutableCandidate: Identifiable, Hashable, Sendable {
    public var id: URL { url }
    public let url: URL
    public let relativePath: String
    public let sizeBytes: Int64
    public let score: Int
    public var isLikelyHelper: Bool { score < 0 }
}

/// Ranks the .exe files in a game folder so the real game binary comes first
/// (e.g. `GTA5.exe` / `PlayGTAV.exe` above `uninstall.exe` or `vcredist_x64.exe`).
public enum ExecutableRanker {
    static let helperWords = [
        "unins", "uninstall", "setup", "install", "redist", "vcredist", "vc_redist", "dxsetup", "directx",
        "crash", "reporter", "report", "dotnet", "ndp", "prereq", "easyanticheat", "battleye", "beservice",
        "eac_", "updater", "update", "patch", "config", "dxwebsetup", "physx", "oalinst", "cefprocess",
        "unitycrashhandler", "helper", "server", "dedicated", "editor", "benchmark", "7z", "python", "java",
        "touchup", "cleanup", "register", "activation", "ue4prereq", "ueprereq", "socialclub", "notification",
        "overlay", "webhelper", "service", "-cmd", "_cmd", "quicksfv", "dxdiag", "vulkan", "nvidia", "amd"
    ]
    static let helperFolders = ["redist", "_commonredist", "commonredist", "directx", "dotnet", "support",
                                "installers", "__installer", "vcredist", "easyanticheat", "battleye", "tools",
                                "engine/extras", "prereq"]

    public static func rank(folder: URL, gameName: String? = nil, maxDepth: Int = 5) -> [ExecutableCandidate] {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
                                             options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        let base = folder.standardizedFileURL.path
        var out: [ExecutableCandidate] = []
        var visited = 0
        for case let url as URL in enumerator {
            visited += 1
            if visited > 40_000 { break }
            let relative = String(url.standardizedFileURL.path.dropFirst(base.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let depth = relative.split(separator: "/").count - 1
            if depth >= maxDepth { enumerator.skipDescendants(); continue }
            guard url.pathExtension.lowercased() == "exe" else { continue }
            let size = Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            out.append(ExecutableCandidate(url: url, relativePath: relative, sizeBytes: size,
                                           score: score(relativePath: relative, size: size, gameName: gameName)))
        }
        return out.sorted { $0.score != $1.score ? $0.score > $1.score : $0.relativePath < $1.relativePath }
    }

    public static func best(in folder: URL, gameName: String? = nil) -> URL? {
        rank(folder: folder, gameName: gameName).first { !$0.isLikelyHelper }?.url
    }

    static func normalize(_ s: String) -> String {
        s.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    public static func score(relativePath: String, size: Int64, gameName: String?) -> Int {
        let lower = relativePath.lowercased()
        let file = (lower as NSString).lastPathComponent
        let stem = (file as NSString).deletingPathExtension
        let folders = (lower as NSString).deletingLastPathComponent
        var score = 50

        if helperWords.contains(where: { stem.contains($0) }) { score -= 120 }
        if helperFolders.contains(where: { folders.contains($0) }) { score -= 80 }
        let depth = lower.split(separator: "/").count - 1
        score -= depth * 4

        // Unreal Engine games: <Name>/Binaries/Win64/<Name>-Win64-Shipping.exe
        if stem.hasSuffix("-win64-shipping") || stem.hasSuffix("-wingdk-shipping") { score += 40 }
        if folders.hasSuffix("binaries/win64") { score += 10 }
        if stem.contains("launcher") { score -= 8 }
        if stem.hasPrefix("play") { score += 4 }

        // Bigger binaries are more likely the actual game.
        if size > 0 {
            let mb = Double(size) / 1_048_576
            score += min(30, Int(log2(max(1, mb)) * 4))
        }

        if let gameName {
            let name = normalize(gameName)
            let s = normalize(stem)
            if !name.isEmpty, !s.isEmpty {
                if s == name { score += 40 } else if name.contains(s) || s.contains(name) { score += 25 }
                let initials = gameName.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                    .compactMap { $0.first.map { String($0).lowercased() } }.joined()
                if initials.count >= 2, s.hasPrefix(initials) { score += 15 }
            }
        }
        return score
    }
}
