import XCTest
@testable import VesselCore

final class GPTKImporterTests: XCTestCase {
    /// Lays out a fake toolkit that mirrors Apple's `redist/lib` structure.
    func makeToolkit(at root: URL, validBinary: Bool = true) throws {
        let lib = root.appendingPathComponent("Evaluation environment/redist/lib")
        let framework = lib.appendingPathComponent("external/D3DMetal.framework/Versions/A")
        try FileManager.default.createDirectory(at: framework, withIntermediateDirectories: true)
        let magic = Data(validBinary ? [0xCF, 0xFA, 0xED, 0xFE, 0, 0] : [0x00, 0x01, 0x02, 0x03])
        try magic.write(to: framework.appendingPathComponent("D3DMetal"))
        try Data([0xCA, 0xFE, 0xBA, 0xBE, 0, 0]).write(to: lib.appendingPathComponent("external/libd3dshared.dylib"))
        try TestSupport.write("MZ", to: lib.appendingPathComponent("wine/x86_64-windows/d3d11.dll"))
        try TestSupport.write("MZ", to: lib.appendingPathComponent("wine/x86_64-windows/dxgi.dll"))
        try TestSupport.write("so", to: lib.appendingPathComponent("wine/x86_64-unix/d3d11.so"))
    }

    func testImportsFromFolderAndValidates() async throws {
        let paths = try TestSupport.paths()
        let source = try TestSupport.temporaryDirectory().appendingPathComponent("Game Porting Toolkit 2.1")
        try makeToolkit(at: source)
        let info = try await GPTKImporter(paths: paths).importToolkit(from: source)
        XCTAssertEqual(info.version, "2.1")
        XCTAssertTrue(info.hasWineDLLs)
        let lib = GPTKImporter.libraryDirectory(paths)
        XCTAssertTrue(FileManager.default.fileExists(atPath: lib.appendingPathComponent("external/D3DMetal.framework").path))
    }

    func testRejectsInvalidBinary() async throws {
        let paths = try TestSupport.paths()
        let source = try TestSupport.temporaryDirectory()
        try makeToolkit(at: source, validBinary: false)
        do {
            _ = try await GPTKImporter(paths: paths).importToolkit(from: source)
            XCTFail("Expected an invalid toolkit error")
        } catch let error as VesselError {
            guard case .gptkInvalid = error else { return XCTFail("Unexpected \(error)") }
        }
    }

    func testMissingToolkitIsReported() async throws {
        let paths = try TestSupport.paths()
        let empty = try TestSupport.temporaryDirectory()
        do {
            _ = try await GPTKImporter(paths: paths).importToolkit(from: empty)
            XCTFail("Expected not found")
        } catch let error as VesselError {
            guard case .gptkNotFound = error else { return XCTFail("Unexpected \(error)") }
        }
    }

    func testMergeOverlaysFilesAndKeepsOthers() throws {
        let dir = try TestSupport.temporaryDirectory()
        let base = dir.appendingPathComponent("base")
        let overlay = dir.appendingPathComponent("overlay")
        try TestSupport.write("wine", to: base.appendingPathComponent("wine/x86_64-windows/d3d11.dll"))
        try TestSupport.write("keep", to: base.appendingPathComponent("wine/x86_64-windows/kernel32.dll"))
        try TestSupport.write("metal", to: overlay.appendingPathComponent("wine/x86_64-windows/d3d11.dll"))
        try TestSupport.write("fw", to: overlay.appendingPathComponent("external/D3DMetal.framework/D3DMetal"))
        try FileOps.merge(overlay, into: base)
        XCTAssertEqual(try String(contentsOf: base.appendingPathComponent("wine/x86_64-windows/d3d11.dll"), encoding: .utf8), "metal")
        XCTAssertEqual(try String(contentsOf: base.appendingPathComponent("wine/x86_64-windows/kernel32.dll"), encoding: .utf8), "keep")
        XCTAssertTrue(FileManager.default.fileExists(atPath: base.appendingPathComponent("external/D3DMetal.framework/D3DMetal").path))
    }

    func testRuntimeWithoutGPTKFallsBackToDXVK() throws {
        let paths = try TestSupport.paths()
        let runtime = RuntimeManager(paths: paths)
        XCTAssertFalse(runtime.isInstalled)
        XCTAssertEqual(runtime.effectiveBackend(for: .d3dMetal), .dxvk)
        XCTAssertEqual(runtime.effectiveBackend(for: .wineD3D), .wineD3D)
        XCTAssertFalse(runtime.isDXVKInstalled)
        XCTAssertThrowsError(try runtime.wineBinary(for: .wineD3D)) { error in
            XCTAssertEqual(error as? VesselError, .runtimeNotInstalled)
        }
    }

    func testSystemReportLogic() {
        let ok = SystemReport(chipName: "Apple M2", isAppleSilicon: true,
                              osVersion: OperatingSystemVersion(majorVersion: 14, minorVersion: 5, patchVersion: 0),
                              rosettaInstalled: true, freeDiskBytes: 100_000_000_000)
        XCTAssertTrue(ok.canContinue)
        XCTAssertTrue(ok.items.allSatisfy { $0.status == .passed })
        let intel = SystemReport(chipName: "Intel Core i9", isAppleSilicon: false,
                                 osVersion: OperatingSystemVersion(majorVersion: 14, minorVersion: 0, patchVersion: 0),
                                 rosettaInstalled: true, freeDiskBytes: 100_000_000_000)
        XCTAssertTrue(intel.hasBlocker)
        XCTAssertFalse(intel.canContinue)
        let noRosetta = SystemReport(chipName: "Apple M1", isAppleSilicon: true,
                                     osVersion: OperatingSystemVersion(majorVersion: 15, minorVersion: 0, patchVersion: 0),
                                     rosettaInstalled: false, freeDiskBytes: 5_000_000_000)
        XCTAssertFalse(noRosetta.hasBlocker)
        XCTAssertFalse(noRosetta.canContinue)
        XCTAssertEqual(noRosetta.items.first { $0.kind == .diskSpace }?.status, .warning)
    }
}
