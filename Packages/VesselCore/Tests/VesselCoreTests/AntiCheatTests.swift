import XCTest
@testable import VesselCore

final class AntiCheatTests: XCTestCase {
    func testDetectsEasyAntiCheat() throws {
        let report = AntiCheatDetector.scan(try TestSupport.fixture("AntiCheat/EACGame"))
        XCTAssertEqual(report.detected.map(\.id), ["eac"])
        XCTAssertFalse(report.isClean)
        XCTAssertTrue(report.detected[0].explanation.contains("story"))
    }

    func testDetectsBattlEye() throws {
        XCTAssertEqual(AntiCheatDetector.scan(try TestSupport.fixture("AntiCheat/BattlEyeGame")).detected.map(\.id), ["battleye"])
    }

    func testDetectsMultipleSystems() throws {
        let ids = Set(AntiCheatDetector.scan(try TestSupport.fixture("AntiCheat/MultiGame")).detected.map(\.id))
        XCTAssertEqual(ids, ["ricochet", "vanguard"])
    }

    func testCleanGameHasNoFalsePositives() throws {
        let report = AntiCheatDetector.scan(try TestSupport.fixture("AntiCheat/CleanGame"))
        XCTAssertTrue(report.isClean, "Unexpected: \(report.summary)")
        XCTAssertGreaterThan(report.scannedFiles, 0)
        XCTAssertEqual(report.summary, "No anti-cheat detected")
    }

    func testDepthLimitIsRespected() throws {
        let dir = try TestSupport.temporaryDirectory()
        try TestSupport.write("x", to: dir.appendingPathComponent("a/b/c/d/e/f/g/h/BEClient_x64.dll"))
        XCTAssertTrue(AntiCheatDetector.scan(dir, maxDepth: 3).isClean)
        XCTAssertFalse(AntiCheatDetector.scan(dir, maxDepth: 12).isClean)
    }

    func testMissingFolderIsClean() {
        XCTAssertTrue(AntiCheatDetector.scan(URL(fileURLWithPath: "/nonexistent/\(UUID().uuidString)")).isClean)
    }

    func testSystemsHaveUniqueIDs() {
        XCTAssertEqual(Set(AntiCheatDetector.systems.map(\.id)).count, AntiCheatDetector.systems.count)
        XCTAssertNotNil(AntiCheatDetector.system(id: "eac"))
    }
}
