import Foundation

public struct LogFile: Identifiable, Hashable, Sendable {
    public var id: URL { url }
    public let url: URL
    public let createdAt: Date
    public let sizeBytes: Int64
    public var title: String {
        url.deletingPathExtension().lastPathComponent
    }
}

/// One log file per launch in `Logs/`, newest first, with automatic pruning.
public struct LogManager: Sendable {
    public let directory: URL
    public let keep: Int

    public init(paths: AppPaths, keep: Int = 60) {
        self.directory = paths.logsRoot
        self.keep = keep
    }

    static let stampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return f
    }()

    public static func sanitize(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_ "))
        let cleaned = String(name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "Wine" : String(cleaned.prefix(48))
    }

    /// Creates a new log file with a diagnostic header and returns its URL.
    public func createLog(for name: String, header: [String: String], commandLine: String) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let stamp = Self.stampFormatter.string(from: Date())
        var url = directory.appendingPathComponent("\(Self.sanitize(name)) \(stamp).log")
        var counter = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent("\(Self.sanitize(name)) \(stamp) \(counter).log")
            counter += 1
        }
        var text = "=== \(AppIdentity.name) launch log ===\n"
        for key in header.keys.sorted() { text += "\(key): \(header[key] ?? "")\n" }
        text += "Command: \(commandLine)\n"
        text += "=====================================\n\n"
        guard FileManager.default.createFile(atPath: url.path, contents: Data(text.utf8)) else {
            throw VesselError.fileSystem("Could not create log file in \(directory.path)")
        }
        prune()
        return url
    }

    public func list() -> [LogFile] {
        let keys: [URLResourceKey] = [.creationDateKey, .fileSizeKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys) else {
            return []
        }
        return files.filter { $0.pathExtension == "log" }.map { url in
            let values = try? url.resourceValues(forKeys: Set(keys))
            return LogFile(url: url, createdAt: values?.creationDate ?? .distantPast,
                           sizeBytes: Int64(values?.fileSize ?? 0))
        }
        .sorted { $0.createdAt > $1.createdAt }
    }

    /// Reads at most the last `limit` bytes so huge logs stay responsive in the viewer.
    public func read(_ url: URL, limit: Int = 2_000_000) -> String {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return "" }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        let start = size > UInt64(limit) ? size - UInt64(limit) : 0
        try? handle.seek(toOffset: start)
        let data = (try? handle.readToEnd()) ?? Data()
        let text = String(decoding: data, as: UTF8.self)
        return start > 0 ? "… (showing the last \(limit / 1000) KB)\n" + text : text
    }

    public func prune() {
        let logs = list()
        guard logs.count > keep else { return }
        for log in logs.dropFirst(keep) { try? FileManager.default.removeItem(at: log.url) }
    }

    public func deleteAll() {
        for log in list() { try? FileManager.default.removeItem(at: log.url) }
    }
}
