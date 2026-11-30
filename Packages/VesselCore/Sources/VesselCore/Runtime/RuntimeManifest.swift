import Foundation

/// A pinned, checksum-verified Wine build. Bump these values (and re-run CI) to update Wine.
public struct RuntimeManifest: Codable, Sendable, Equatable {
    public let version: String
    public let flavor: String
    public let url: URL
    public let sha256: String
    public let sizeBytes: Int64
    public let sourceName: String

    public init(version: String, flavor: String, url: URL, sha256: String, sizeBytes: Int64, sourceName: String) {
        self.version = version
        self.flavor = flavor
        self.url = url
        self.sha256 = sha256
        self.sizeBytes = sizeBytes
        self.sourceName = sourceName
    }

    public var archiveFileName: String { url.lastPathComponent }
    public var displayName: String { "Wine \(flavor.capitalized) \(version)" }

    /// Gcenx's WineHQ-equivalent macOS build (also what Homebrew's `wine-stable` cask installs).
    public static let pinned = RuntimeManifest(
        version: "11.0_1",
        flavor: "stable",
        url: URL(string: "https://github.com/Gcenx/macOS_Wine_builds/releases/download/11.0_1/wine-stable-11.0_1-macos-x64.tar.xz")
            ?? URL(fileURLWithPath: "/"),
        sha256: "b50dc50ec7f41d58b115a6b685d4d1315ba3c797bd3aa0f49213f2703cb82388",
        sizeBytes: 185_303_032,
        sourceName: "Gcenx macOS Wine builds"
    )

    /// GitHub API endpoint used by the optional "check for runtime updates" feature.
    public static let releasesAPI = URL(string: "https://api.github.com/repos/Gcenx/macOS_Wine_builds/releases?per_page=20")
}

/// DXVK for macOS (Gcenx): DirectX 10/11 → Vulkan (MoltenVK). Used when D3DMetal isn't imported.
public struct DXVKManifest: Sendable, Equatable {
    public let version: String
    public let url: URL
    public let sha256: String

    public static let pinned = DXVKManifest(
        version: "1.10.3-20230507-repack",
        url: URL(string: "https://github.com/Gcenx/DXVK-macOS/releases/download/v1.10.3-20230507-repack/dxvk-macOS-async-v1.10.3-20230507-repack.tar.gz")
            ?? URL(fileURLWithPath: "/"),
        sha256: "acd1520ad105d8ef124a09c8e11a259a5dc8bdc565ad18e0e52693f9807b2477")
}
