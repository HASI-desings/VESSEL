import XCTest
@testable import VesselCore

final class SteamManifestTests: XCTestCase {
    func testParsesInstalledGameManifest() throws {
        let text = try String(contentsOf: try TestSupport.fixture("Steam/appmanifest_271590.acf"), encoding: .utf8)
        let manifest = try SteamAppManifest.parse(text)
        XCTAssertEqual(manifest.appID, "271590")
        XCTAssertEqual(manifest.name, "Grand Theft Auto V")
        XCTAssertEqual(manifest.installDir, "Grand Theft Auto V")
        XCTAssertTrue(manifest.isFullyInstalled)
        XCTAssertTrue(manifest.isGame)
        XCTAssertEqual(manifest.sizeOnDisk, 104_857_600_000)
    }

    func testRedistributablesAreNotGames() throws {
        let text = try String(contentsOf: try TestSupport.fixture("Steam/appmanifest_228980.acf"), encoding: .utf8)
        XCTAssertFalse(try SteamAppManifest.parse(text).isGame)
    }

    func testPartiallyInstalledGameIsDetected() throws {
        let text = try String(contentsOf: try TestSupport.fixture("Steam/appmanifest_1551360.acf"), encoding: .utf8)
        let manifest = try SteamAppManifest.parse(text)
        XCTAssertEqual(manifest.name, "Forza Horizon 5")
        XCTAssertFalse(manifest.isFullyInstalled, "StateFlags 1026 means an update is pending, not fully installed")
    }

    func testLibraryFolders() throws {
        let text = try String(contentsOf: try TestSupport.fixture("Steam/libraryfolders.vdf"), encoding: .utf8)
        XCTAssertEqual(try SteamAppManifest.libraryPaths(fromLibraryFolders: text),
                       [#"C:\Program Files (x86)\Steam"#, #"D:\SteamLibrary"#])
    }

    func testVDFEscapesNestingAndCaseInsensitiveKeys() throws {
        let node = try VDFParser.parse(#""Root" { "Key" "va\"lue" "Child" { "deep" "1" } bare value }"#)
        XCTAssertEqual(node["root"]?["key"]?.string, "va\"lue")
        XCTAssertEqual(node["ROOT"]?["child"]?["DEEP"]?.string, "1")
        XCTAssertEqual(node["Root"]?["bare"]?.string, "value")
    }

    func testMalformedVDFThrows() {
        XCTAssertThrowsError(try VDFParser.parse(#""AppState" { "appid" "1""#))
        XCTAssertThrowsError(try VDFParser.parse("}"))
        XCTAssertThrowsError(try SteamAppManifest.parse(#""Other" { }"#))
    }

    func testScannerFindsSteamGameInsideBottle() throws {
        let paths = try TestSupport.paths()
        let store = BottleStore(paths: paths)
        let bottle = try store.create(name: "Steam")
        let location = store.location(of: bottle)
        let steamapps = location.driveC.appendingPathComponent("Program Files (x86)/Steam/steamapps")
        for name in ["appmanifest_271590.acf", "appmanifest_228980.acf", "appmanifest_1551360.acf"] {
            try FileManager.default.createDirectory(at: steamapps, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: try TestSupport.fixture("Steam/\(name)"),
                                             to: steamapps.appendingPathComponent(name))
        }
        let game = steamapps.appendingPathComponent("common/Grand Theft Auto V")
        try FileManager.default.createDirectory(at: game, withIntermediateDirectories: true)
        try Data(count: 6_000_000).write(to: game.appendingPathComponent("GTA5.exe"))
        try TestSupport.write("x", to: game.appendingPathComponent("uninstall.exe"))

        let games = LibraryScanner().scan(location)
        XCTAssertEqual(games.count, 1)
        XCTAssertEqual(games.first?.name, "Grand Theft Auto V")
        XCTAssertEqual(games.first?.steamAppID, "271590")
        XCTAssertEqual(games.first?.source, .steam)
        XCTAssertEqual(games.first.map { URL(fileURLWithPath: $0.executablePath).lastPathComponent }, "GTA5.exe")
    }
}
