import XCTest
@testable import VesselCore

final class LibraryTests: XCTestCase {
    func testLibraryPersistenceAndMerge() throws {
        let paths = try TestSupport.paths()
        let store = LibraryStore(paths: paths)
        XCTAssertEqual(try store.load(), [])
        let bottle = UUID()
        var game = Game(name: "Hades", bottleID: bottle, executablePath: "/b/drive_c/Hades/Hades.exe",
                        addedAt: Date(timeIntervalSince1970: 1_600_000_000))
        game.totalPlaySeconds = 4000
        game.lastPlayed = Date(timeIntervalSince1970: 1_700_000_000)
        try store.save([game])
        XCTAssertEqual(try store.load(), [game])

        let dupe = Game(name: "hades", bottleID: bottle, executablePath: "/B/DRIVE_C/hades/hades.exe")
        let steamA = Game(name: "GTA", bottleID: bottle, executablePath: "/x/GTA5.exe", source: .steam, steamAppID: "271590")
        let steamB = Game(name: "GTA", bottleID: bottle, executablePath: "/x/PlayGTAV.exe", source: .steam, steamAppID: "271590")
        let merged = LibraryStore.merge(existing: [game], discovered: [dupe, steamA, steamB])
        XCTAssertEqual(merged.added.map(\.executablePath), ["/x/GTA5.exe"])
        XCTAssertEqual(merged.games.count, 2)
    }

    func testPlayTimeFormatting() {
        var game = Game(name: "X", bottleID: UUID(), executablePath: "/x.exe")
        XCTAssertEqual(game.formattedPlayTime, "Never played")
        game.totalPlaySeconds = 30
        XCTAssertEqual(game.formattedPlayTime, "< 1 min")
        game.totalPlaySeconds = 45 * 60
        XCTAssertEqual(game.formattedPlayTime, "45 min")
        game.totalPlaySeconds = 90 * 60
        XCTAssertEqual(game.formattedPlayTime, "1.5 h")
    }

    func testExecutableRankingPrefersGameBinary() throws {
        let dir = try TestSupport.temporaryDirectory()
        let root = dir.appendingPathComponent("Grand Theft Auto V")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Redistributables"), withIntermediateDirectories: true)
        try Data(count: 3_000_000).write(to: root.appendingPathComponent("GTA5.exe"))
        try Data(count: 400_000).write(to: root.appendingPathComponent("PlayGTAV.exe"))
        try Data(count: 900_000).write(to: root.appendingPathComponent("uninstall.exe"))
        try Data(count: 2_000_000).write(to: root.appendingPathComponent("Redistributables/vcredist_x64.exe"))
        try Data(count: 10).write(to: root.appendingPathComponent("readme.txt"))

        let ranked = ExecutableRanker.rank(folder: root, gameName: "Grand Theft Auto V")
        XCTAssertEqual(ranked.count, 4)
        let topTwo = Set(ranked.prefix(2).map(\.url.lastPathComponent))
        XCTAssertEqual(topTwo, ["GTA5.exe", "PlayGTAV.exe"])
        XCTAssertTrue(ranked.suffix(2).allSatisfy(\.isLikelyHelper))
        XCTAssertEqual(ExecutableRanker.best(in: root, gameName: "Grand Theft Auto V")?.lastPathComponent, "GTA5.exe")
    }

    func testUnrealShippingBinaryWins() throws {
        let dir = try TestSupport.temporaryDirectory()
        try Data(count: 200_000).write(to: dir.appendingPathComponent("Stray.exe"))
        let bin = dir.appendingPathComponent("Hk_project/Binaries/Win64")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        try Data(count: 80_000_000).write(to: bin.appendingPathComponent("Stray-Win64-Shipping.exe"))
        XCTAssertEqual(ExecutableRanker.best(in: dir, gameName: "Stray")?.lastPathComponent, "Stray-Win64-Shipping.exe")
    }

    func testLaunchersCatalog() {
        XCTAssertEqual(Set(Launchers.all.map(\.id)), ["steam", "epic", "gog", "ea", "ubisoft", "battlenet"])
        for launcher in Launchers.all {
            XCTAssertEqual(launcher.installerURL.scheme, "https", launcher.name)
            XCTAssertTrue(launcher.installedExecutable.hasPrefix("C:\\"), launcher.name)
        }
        XCTAssertTrue(Launchers.steam.matches(executable: URL(fileURLWithPath: "/x/Steam.exe")))
        for component in RuntimeComponent.all {
            for step in component.steps {
                if let url = step.url {
                    XCTAssertEqual(url.scheme, "https")
                    XCTAssertTrue(url.host?.contains("microsoft.com") == true || url.host == "aka.ms", "\(url)")
                }
            }
        }
    }

    func testErrorsHaveMessagesAndSuggestions() {
        let samples: [VesselError] = [.rosettaMissing, .runtimeNotInstalled, .gptkInvalid("x"),
                                      .checksumMismatch(expected: "a", actual: "b"), .missingAPIKey,
                                      .processFailed(command: "wine", exitCode: 1, output: "")]
        for error in samples {
            XCTAssertFalse((error.errorDescription ?? "").isEmpty)
            XCTAssertFalse((error.recoverySuggestion ?? "").isEmpty)
        }
        XCTAssertEqual(VesselError.describe(CancellationError()).message, "The operation was cancelled.")
    }
}
