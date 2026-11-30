import XCTest
@testable import VesselCore

final class ChecksumTests: XCTestCase {
    func testKnownVectorForData() {
        XCTAssertEqual(Checksum.sha256(of: Data("abc".utf8)),
                       "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    func testStreamingFileMatchesInMemoryDigest() throws {
        let dir = try TestSupport.temporaryDirectory()
        let file = dir.appendingPathComponent("blob.bin")
        var bytes = Data()
        for i in 0..<300_000 { bytes.append(UInt8(i % 251)) }
        try bytes.write(to: file)
        XCTAssertEqual(try Checksum.sha256(of: file, chunkSize: 4096), Checksum.sha256(of: bytes))
    }

    func testVerifyAcceptsMatchingDigestCaseInsensitively() throws {
        let dir = try TestSupport.temporaryDirectory()
        let file = dir.appendingPathComponent("ok.txt")
        try TestSupport.write("abc", to: file)
        XCTAssertNoThrow(try Checksum.verify(file, expected: "BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    func testVerifyRejectsMismatchAndDeletesFile() throws {
        let dir = try TestSupport.temporaryDirectory()
        let file = dir.appendingPathComponent("bad.txt")
        try TestSupport.write("tampered", to: file)
        XCTAssertThrowsError(try Checksum.verify(file, expected: String(repeating: "0", count: 64))) { error in
            guard case VesselError.checksumMismatch(let expected, let actual)? = error as? VesselError else {
                return XCTFail("Unexpected error \(error)")
            }
            XCTAssertEqual(expected, String(repeating: "0", count: 64))
            XCTAssertEqual(actual.count, 64)
            XCTAssertNotNil((error as? VesselError)?.recoverySuggestion)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path), "Corrupt downloads must be removed")
    }

    func testPinnedManifestIsWellFormed() {
        let manifest = RuntimeManifest.pinned
        XCTAssertEqual(manifest.sha256.count, 64)
        XCTAssertTrue(manifest.sha256.allSatisfy { $0.isHexDigit })
        XCTAssertEqual(manifest.url.scheme, "https")
        XCTAssertEqual(manifest.url.host, "github.com")
        XCTAssertTrue(manifest.url.path.contains(manifest.version))
        XCTAssertGreaterThan(manifest.sizeBytes, 50_000_000)
    }

    func testVersionComparison() {
        XCTAssertEqual(RuntimeManager.compareVersions("11.0_1", "11.0"), .orderedDescending)
        XCTAssertEqual(RuntimeManager.compareVersions("10.9", "11.0_1"), .orderedAscending)
        XCTAssertEqual(RuntimeManager.compareVersions("11.0_1", "11.0_1"), .orderedSame)
    }
}

final class BundledRuntimeScriptTests: XCTestCase {
    /// The build script that bundles Wine/DXVK must pin exactly the same files as the app.
    func testFetchScriptMatchesPinnedManifests() throws {
        let script = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("scripts/fetch-bundled-runtime.sh")
        let text = try String(contentsOf: script, encoding: .utf8)
        XCTAssertTrue(text.contains(RuntimeManifest.pinned.url.absoluteString))
        XCTAssertTrue(text.contains(RuntimeManifest.pinned.sha256))
        XCTAssertTrue(text.contains(DXVKManifest.pinned.url.absoluteString))
        XCTAssertTrue(text.contains(DXVKManifest.pinned.sha256))
    }
}
