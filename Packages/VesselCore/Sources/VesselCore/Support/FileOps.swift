import Foundation

public enum FileOps {
    /// Recursively merges `source` into `destination`, replacing files that already exist.
    /// Symlinks are copied as links (framework bundles depend on them).
    public static func merge(_ source: URL, into destination: URL, fileManager fm: FileManager = .default) throws {
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        let items = try fm.contentsOfDirectory(at: source, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        for item in items {
            let values = try item.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            let target = destination.appendingPathComponent(item.lastPathComponent)
            if values.isDirectory == true, values.isSymbolicLink != true {
                var isDir: ObjCBool = false
                if fm.fileExists(atPath: target.path, isDirectory: &isDir), !isDir.boolValue {
                    try fm.removeItem(at: target)
                }
                try merge(item, into: target, fileManager: fm)
            } else {
                if (try? target.checkResourceIsReachable()) == true || isSymlink(target) {
                    try fm.removeItem(at: target)
                }
                try fm.copyItem(at: item, to: target)
            }
        }
    }

    public static func isSymlink(_ url: URL) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil
    }

    /// Size of a directory tree in bytes (allocated size, best effort).
    public static func directorySize(_ url: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in enumerator {
            let values = try? file.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey])
            if values?.isRegularFile == true { total += Int64(values?.totalFileAllocatedSize ?? 0) }
        }
        return total
    }

    /// Removes the macOS quarantine flag so Gatekeeper does not block downloaded Wine binaries.
    public static func removeQuarantine(_ url: URL) async {
        _ = try? await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/xattr"),
                                         arguments: ["-dr", "com.apple.quarantine", url.path], timeout: 120)
    }

    /// Finds directories with a given name below `root`, breadth first, bounded by depth.
    public static func findDirectories(named name: String, under root: URL, maxDepth: Int) -> [URL] {
        var results: [URL] = []
        var frontier: [(URL, Int)] = [(root, 0)]
        let fm = FileManager.default
        while !frontier.isEmpty {
            let (dir, depth) = frontier.removeFirst()
            guard let children = try? fm.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles]) else { continue }
            for child in children {
                let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard values?.isDirectory == true, values?.isSymbolicLink != true else { continue }
                if child.lastPathComponent == name {
                    results.append(child)
                } else if depth + 1 < maxDepth {
                    frontier.append((child, depth + 1))
                }
            }
        }
        return results
    }
}
