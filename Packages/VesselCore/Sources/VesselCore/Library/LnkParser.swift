import Foundation

/// Minimal [MS-SHLLINK] reader: enough to resolve Start Menu shortcuts to their target program.
public struct ShellLink: Equatable, Sendable {
    public var targetPath: String?
    public var relativePath: String?
    public var workingDirectory: String?
    public var arguments: String?
    public var name: String?

    public static func parse(_ data: Data) throws -> ShellLink {
        let bytes = [UInt8](data)
        let reader = Reader(bytes: bytes)
        guard bytes.count >= 76, try reader.u32(at: 0) == 0x4C else {
            throw VesselError.parseError("Not a Windows shortcut")
        }
        let flags = try reader.u32(at: 20)
        let hasIDList = flags & 0x1 != 0
        let hasLinkInfo = flags & 0x2 != 0
        let hasName = flags & 0x4 != 0
        let hasRelative = flags & 0x8 != 0
        let hasWorkingDir = flags & 0x10 != 0
        let hasArguments = flags & 0x20 != 0
        let isUnicode = flags & 0x80 != 0

        var offset = 76
        if hasIDList {
            offset += 2 + Int(try reader.u16(at: offset))
        }
        var link = ShellLink()
        if hasLinkInfo {
            let start = offset
            let size = Int(try reader.u32(at: start))
            let headerSize = Int(try reader.u32(at: start + 4))
            let infoFlags = try reader.u32(at: start + 8)
            if infoFlags & 0x1 != 0 {
                let baseOffset = Int(try reader.u32(at: start + 16))
                let suffixOffset = Int(try reader.u32(at: start + 24))
                var base = try reader.cString(at: start + baseOffset)
                var suffix = try reader.cString(at: start + suffixOffset)
                if headerSize >= 0x24 {
                    let uBase = Int(try reader.u32(at: start + 28))
                    let uSuffix = Int(try reader.u32(at: start + 32))
                    if uBase > 0 { base = try reader.utf16CString(at: start + uBase) }
                    if uSuffix > 0 { suffix = try reader.utf16CString(at: start + uSuffix) }
                }
                let joined = suffix.isEmpty ? base : (base.hasSuffix("\\") ? base + suffix : base + "\\" + suffix)
                link.targetPath = joined.isEmpty ? nil : joined
            }
            offset = start + size
        }
        func readString() throws -> String {
            let count = Int(try reader.u16(at: offset))
            offset += 2
            let value: String
            if isUnicode {
                value = try reader.utf16(at: offset, count: count)
                offset += count * 2
            } else {
                value = try reader.ascii(at: offset, count: count)
                offset += count
            }
            return value
        }
        if hasName { link.name = try readString() }
        if hasRelative { link.relativePath = try readString() }
        if hasWorkingDir { link.workingDirectory = try readString() }
        if hasArguments { link.arguments = try readString() }
        return link
    }

    public static func parse(contentsOf url: URL) throws -> ShellLink {
        do {
            return try parse(try Data(contentsOf: url))
        } catch let error as VesselError {
            throw error
        } catch {
            throw VesselError.parseError("\(url.lastPathComponent): \(error.localizedDescription)")
        }
    }

    private struct Reader {
        let bytes: [UInt8]

        func check(_ offset: Int, _ length: Int) throws {
            guard offset >= 0, length >= 0, offset + length <= bytes.count else {
                throw VesselError.parseError("Shortcut file is truncated")
            }
        }
        func u16(at o: Int) throws -> UInt16 {
            try check(o, 2)
            return UInt16(bytes[o]) | UInt16(bytes[o + 1]) << 8
        }
        func u32(at o: Int) throws -> UInt32 {
            try check(o, 4)
            return UInt32(bytes[o]) | UInt32(bytes[o + 1]) << 8 | UInt32(bytes[o + 2]) << 16 | UInt32(bytes[o + 3]) << 24
        }
        func cString(at o: Int) throws -> String {
            try check(o, 1)
            var end = o
            while end < bytes.count, bytes[end] != 0 { end += 1 }
            return String(decoding: bytes[o..<end], as: UTF8.self)
        }
        func utf16CString(at o: Int) throws -> String {
            try check(o, 2)
            var units: [UInt16] = []
            var i = o
            while i + 1 < bytes.count {
                let u = UInt16(bytes[i]) | UInt16(bytes[i + 1]) << 8
                if u == 0 { break }
                units.append(u)
                i += 2
            }
            return String(decoding: units, as: UTF16.self)
        }
        func utf16(at o: Int, count: Int) throws -> String {
            try check(o, count * 2)
            let units = (0..<count).map { UInt16(bytes[o + $0 * 2]) | UInt16(bytes[o + $0 * 2 + 1]) << 8 }
            return String(decoding: units, as: UTF16.self)
        }
        func ascii(at o: Int, count: Int) throws -> String {
            try check(o, count)
            return String(decoding: bytes[o..<(o + count)], as: UTF8.self)
        }
    }
}
