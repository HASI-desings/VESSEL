import Foundation
import XCTest
@testable import VesselCore

enum TestSupport {
    static func temporaryDirectory(_ name: String = #function) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("VesselTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func paths() throws -> AppPaths {
        let root = try temporaryDirectory()
        let paths = AppPaths(configRoot: root)
        try paths.ensureDirectories()
        return paths
    }

    static func fixture(_ relative: String) throws -> URL {
        guard let base = Bundle.module.resourceURL else {
            throw XCTSkip("Test resources are unavailable")
        }
        let url = base.appendingPathComponent("Fixtures").appendingPathComponent(relative)
        guard FileManager.default.fileExists(atPath: url.path) else {
            XCTFail("Missing fixture \(relative)")
            return url
        }
        return url
    }

    static func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
}
