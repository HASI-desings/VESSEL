import XCTest
@testable import VesselCore

final class LnkParserTests: XCTestCase {
    /// Builds a minimal but spec-compliant .lnk: header + LinkInfo (local base path) + unicode string data.
    static func makeLink(target: String, arguments: String?, name: String?) -> Data {
        var data = Data()
        func u16(_ v: UInt16) { data.append(contentsOf: [UInt8(v & 0xFF), UInt8(v >> 8)]) }
        func u32(_ v: UInt32) { for i in 0..<4 { data.append(UInt8((v >> (8 * UInt32(i))) & 0xFF)) } }
        var flags: UInt32 = 0x2 | 0x80 // HasLinkInfo | IsUnicode
        if name != nil { flags |= 0x4 }
        if arguments != nil { flags |= 0x20 }
        // ShellLinkHeader (76 bytes)
        u32(0x4C)
        data.append(contentsOf: [0x01, 0x14, 0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0xC0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x46])
        u32(flags)
        data.append(Data(count: 76 - data.count))
        // LinkInfo
        let base = Array(target.utf8) + [0]
        let headerSize: UInt32 = 0x1C
        let volumeID: [UInt8] = { var v = [UInt8](); let size: UInt32 = 0x11
            for i in 0..<4 { v.append(UInt8((size >> (8 * UInt32(i))) & 0xFF)) }
            v += [3, 0, 0, 0] + [0, 0, 0, 0] + [0x10, 0, 0, 0] + [0]; return v }()
        let volumeOffset = headerSize
        let baseOffset = volumeOffset + UInt32(volumeID.count)
        let suffixOffset = baseOffset + UInt32(base.count)
        let total = suffixOffset + 1
        u32(total); u32(headerSize); u32(0x1); u32(volumeOffset); u32(baseOffset); u32(0); u32(suffixOffset)
        data.append(contentsOf: volumeID)
        data.append(contentsOf: base)
        data.append(0)
        func string(_ s: String) {
            let units = Array(s.utf16)
            u16(UInt16(units.count))
            for unit in units { u16(unit) }
        }
        if let name { string(name) }
        if let arguments { string(arguments) }
        return data
    }

    func testParsesTargetArgumentsAndName() throws {
        let data = Self.makeLink(target: #"C:\Games\Witcher 3\bin\x64\witcher3.exe"#, arguments: "-skipintro", name: "The Witcher 3")
        let link = try ShellLink.parse(data)
        XCTAssertEqual(link.targetPath, #"C:\Games\Witcher 3\bin\x64\witcher3.exe"#)
        XCTAssertEqual(link.arguments, "-skipintro")
        XCTAssertEqual(link.name, "The Witcher 3")
    }

    func testRejectsGarbage() {
        XCTAssertThrowsError(try ShellLink.parse(Data("not a shortcut".utf8)))
        XCTAssertThrowsError(try ShellLink.parse(Data(count: 10)))
    }

    func testTruncatedLinkThrowsInsteadOfCrashing() {
        let data = Self.makeLink(target: #"C:\a.exe"#, arguments: "-x", name: nil)
        XCTAssertThrowsError(try ShellLink.parse(data.prefix(data.count - 3)))
    }

    func testStartMenuScanResolvesShortcut() throws {
        let paths = try TestSupport.paths()
        let store = BottleStore(paths: paths)
        let location = store.location(of: try store.create(name: "Menu"))
        let exe = location.driveC.appendingPathComponent("Games/Hollow/Hollow.exe")
        try TestSupport.write("MZ", to: exe)
        let programs = location.driveC.appendingPathComponent("ProgramData/Microsoft/Windows/Start Menu/Programs/Hollow")
        try FileManager.default.createDirectory(at: programs, withIntermediateDirectories: true)
        try Self.makeLink(target: #"C:\Games\Hollow\Hollow.exe"#, arguments: nil, name: nil)
            .write(to: programs.appendingPathComponent("Hollow.lnk"))
        try Self.makeLink(target: #"C:\Games\Hollow\unins000.exe"#, arguments: nil, name: nil)
            .write(to: programs.appendingPathComponent("Uninstall Hollow.lnk"))

        let games = LibraryScanner().startMenuGames(in: location)
        XCTAssertEqual(games.map(\.name), ["Hollow"])
        XCTAssertEqual(games.first?.source, .startMenu)
    }
}
