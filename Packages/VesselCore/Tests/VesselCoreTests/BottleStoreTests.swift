import XCTest
@testable import VesselCore

final class BottleStoreTests: XCTestCase {
    func testCreateListRenameDuplicateDelete() throws {
        let paths = try TestSupport.paths()
        let store = BottleStore(paths: paths)
        XCTAssertTrue(store.list().isEmpty)

        let gaming = try store.create(name: "  Gaming  ")
        XCTAssertEqual(gaming.name, "Gaming")
        XCTAssertEqual(gaming.windowsVersion, .win10, "Windows 10 is the default")
        XCTAssertTrue(FileManager.default.fileExists(atPath:
            paths.bottlesRoot.appendingPathComponent("\(gaming.id.uuidString)/vessel.json").path))

        let renamed = try store.rename(gaming.id, to: "Steam Games")
        XCTAssertEqual(renamed.name, "Steam Games")
        XCTAssertEqual(try store.bottle(gaming.id).name, "Steam Games")

        // Pretend the prefix has content so duplication copies it.
        try TestSupport.write("[Software]", to: paths.bottleDirectory(for: gaming.id).appendingPathComponent("user.reg"))
        let copy = try store.duplicate(gaming.id)
        XCTAssertEqual(copy.name, "Steam Games Copy")
        XCTAssertNotEqual(copy.id, gaming.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath:
            paths.bottleDirectory(for: copy.id).appendingPathComponent("user.reg").path))
        XCTAssertEqual(try store.bottle(copy.id).id, copy.id, "Duplicated metadata must carry the new identity")
        XCTAssertEqual(store.uniqueCopyName(for: "Steam Games"), "Steam Games Copy 2")

        let updated = try store.setWindowsVersion(copy.id, .win7)
        XCTAssertEqual(updated.windowsVersion, .win7)
        XCTAssertEqual(store.list().count, 2)

        try store.delete(gaming.id)
        XCTAssertEqual(store.list().map(\.id), [copy.id])
        XCTAssertThrowsError(try store.bottle(gaming.id))
        XCTAssertThrowsError(try store.delete(gaming.id))
    }

    func testNameValidation() throws {
        let store = BottleStore(paths: try TestSupport.paths())
        _ = try store.create(name: "Main")
        XCTAssertThrowsError(try store.create(name: "main")) { error in
            XCTAssertEqual(error as? VesselError, .bottleAlreadyExists("main"))
        }
        for bad in ["", "   ", "a/b", "c:d", String(repeating: "x", count: 65), ".."] {
            XCTAssertThrowsError(try store.create(name: bad), "\(bad) should be rejected")
        }
    }

    func testRenameToOwnNameIsAllowed() throws {
        let store = BottleStore(paths: try TestSupport.paths())
        let bottle = try store.create(name: "Same")
        XCTAssertNoThrow(try store.rename(bottle.id, to: "same"))
    }

    func testWindowsPathConversion() throws {
        let dir = try TestSupport.temporaryDirectory()
        let url = BottleStore.unixPath(forWindowsPath: #"C:\Program Files (x86)\Steam\steam.exe"#, in: dir)
        XCTAssertEqual(url?.path, dir.appendingPathComponent("drive_c/Program Files (x86)/Steam/steam.exe").path)
        XCTAssertNil(BottleStore.unixPath(forWindowsPath: "relative\\path.exe", in: dir))
        XCTAssertNil(BottleStore.unixPath(forWindowsPath: #"Q:\missing.exe"#, in: dir), "Unmapped drives resolve to nil")
    }

    func testCaseInsensitiveResolution() throws {
        let dir = try TestSupport.temporaryDirectory()
        try TestSupport.write("x", to: dir.appendingPathComponent("Games/MyGame/Game.EXE"))
        let resolved = BottleStore.resolveCaseInsensitive(dir.appendingPathComponent("games/mygame/game.exe"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: resolved.path))
    }
}
