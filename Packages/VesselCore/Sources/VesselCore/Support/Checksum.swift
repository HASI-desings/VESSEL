import CryptoKit
import Foundation

/// Streaming SHA-256 so multi-hundred-megabyte runtimes never load fully into memory.
public enum Checksum {
    public static func sha256(of url: URL, chunkSize: Int = 4 * 1024 * 1024) throws -> String {
        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: url)
        } catch {
            throw VesselError.fileSystem("Could not open \(url.lastPathComponent) for verification.")
        }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk: Data?
            do {
                chunk = try handle.read(upToCount: chunkSize)
            } catch {
                throw VesselError.fileSystem("Could not read \(url.lastPathComponent): \(error.localizedDescription)")
            }
            guard let data = chunk, !data.isEmpty else { break }
            hasher.update(data: data)
        }
        return hex(hasher.finalize())
    }

    public static func sha256(of data: Data) -> String {
        hex(SHA256.hash(data: data))
    }

    /// Throws `checksumMismatch` (and deletes the file when asked) if the digest differs.
    public static func verify(_ url: URL, expected: String, deleteOnMismatch: Bool = true) throws {
        let actual = try sha256(of: url)
        guard actual.caseInsensitiveCompare(expected) == .orderedSame else {
            if deleteOnMismatch { try? FileManager.default.removeItem(at: url) }
            throw VesselError.checksumMismatch(expected: expected.lowercased(), actual: actual)
        }
    }

    private static func hex<D: Sequence>(_ digest: D) -> String where D.Element == UInt8 {
        digest.map { String(format: "%02x", $0) }.joined()
    }
}
