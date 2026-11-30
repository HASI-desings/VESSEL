import Foundation

/// Valve KeyValues ("VDF"/".acf") node. Keys are matched case-insensitively, as Steam does.
public indirect enum VDFNode: Equatable, Sendable {
    case value(String)
    case object([(key: String, node: VDFNode)])

    public static func == (lhs: VDFNode, rhs: VDFNode) -> Bool {
        switch (lhs, rhs) {
        case let (.value(a), .value(b)): return a == b
        case let (.object(a), .object(b)):
            return a.count == b.count && zip(a, b).allSatisfy { $0.key == $1.key && $0.node == $1.node }
        default: return false
        }
    }

    public subscript(key: String) -> VDFNode? {
        guard case .object(let pairs) = self else { return nil }
        return pairs.first { $0.key.caseInsensitiveCompare(key) == .orderedSame }?.node
    }

    public var string: String? {
        if case .value(let v) = self { return v }
        return nil
    }

    public var children: [(key: String, node: VDFNode)] {
        if case .object(let pairs) = self { return pairs }
        return []
    }
}

public enum VDFParser {
    public static func parse(_ text: String) throws -> VDFNode {
        var tokenizer = Tokenizer(Array(text.unicodeScalars))
        var pairs: [(key: String, node: VDFNode)] = []
        while let token = try tokenizer.next() {
            guard case .string(let key) = token else { throw VesselError.parseError("Unexpected “}” in VDF") }
            pairs.append((key, try parseValue(&tokenizer)))
        }
        return .object(pairs)
    }

    private static func parseValue(_ tokenizer: inout Tokenizer) throws -> VDFNode {
        guard let token = try tokenizer.next() else { throw VesselError.parseError("Unexpected end of VDF") }
        switch token {
        case .string(let value):
            return .value(value)
        case .open:
            var pairs: [(key: String, node: VDFNode)] = []
            while true {
                guard let next = try tokenizer.next() else { throw VesselError.parseError("Unclosed “{” in VDF") }
                switch next {
                case .close: return .object(pairs)
                case .open: throw VesselError.parseError("Unexpected “{” in VDF")
                case .string(let key): pairs.append((key, try parseValue(&tokenizer)))
                }
            }
        case .close:
            throw VesselError.parseError("Unexpected “}” in VDF")
        }
    }

    private enum Token { case string(String), open, close }

    private struct Tokenizer {
        let scalars: [Unicode.Scalar]
        var index = 0
        init(_ scalars: [Unicode.Scalar]) { self.scalars = scalars }

        mutating func next() throws -> Token? {
            skipWhitespaceAndComments()
            guard index < scalars.count else { return nil }
            let c = scalars[index]
            switch c {
            case "{": index += 1; return .open
            case "}": index += 1; return .close
            case "\"": return .string(try quoted())
            default: return .string(bare())
            }
        }

        mutating func skipWhitespaceAndComments() {
            while index < scalars.count {
                let c = scalars[index]
                if c.properties.isWhitespace || c == "\u{FEFF}" {
                    index += 1
                } else if c == "/", index + 1 < scalars.count, scalars[index + 1] == "/" {
                    while index < scalars.count, scalars[index] != "\n" { index += 1 }
                } else if c == "[" { // conditional like [$WIN32]
                    while index < scalars.count, scalars[index] != "]" { index += 1 }
                    index += 1
                } else {
                    return
                }
            }
        }

        mutating func quoted() throws -> String {
            index += 1
            var out = String.UnicodeScalarView()
            while index < scalars.count {
                let c = scalars[index]
                if c == "\\", index + 1 < scalars.count {
                    let n = scalars[index + 1]
                    switch n {
                    case "n": out.append("\n")
                    case "t": out.append("\t")
                    case "\\": out.append("\\")
                    case "\"": out.append("\"")
                    default: out.append(c); out.append(n)
                    }
                    index += 2
                    continue
                }
                if c == "\"" { index += 1; return String(out) }
                out.append(c)
                index += 1
            }
            throw VesselError.parseError("Unterminated string in VDF")
        }

        mutating func bare() -> String {
            var out = String.UnicodeScalarView()
            while index < scalars.count {
                let c = scalars[index]
                if c.properties.isWhitespace || c == "{" || c == "}" || c == "\"" { break }
                out.append(c)
                index += 1
            }
            return String(out)
        }
    }
}

/// An installed Steam game described by `steamapps/appmanifest_<id>.acf`.
public struct SteamAppManifest: Equatable, Sendable {
    public let appID: String
    public let name: String
    public let installDir: String
    public let stateFlags: Int
    public let sizeOnDisk: Int64?

    /// StateFlags bit 4 = fully installed.
    public var isFullyInstalled: Bool { stateFlags & 4 != 0 }

    /// Steamworks redistributables / Proton tools that are not games.
    public static let nonGameAppIDs: Set<String> = ["228980", "1070560", "1391110", "1628350", "1493710", "2180100"]
    public var isGame: Bool { !Self.nonGameAppIDs.contains(appID) }

    public static func parse(_ text: String) throws -> SteamAppManifest {
        let root = try VDFParser.parse(text)
        guard let state = root["AppState"] else { throw VesselError.parseError("Missing AppState in app manifest") }
        guard let appID = state["appid"]?.string, let name = state["name"]?.string,
              let installDir = state["installdir"]?.string else {
            throw VesselError.parseError("App manifest is missing appid, name or installdir")
        }
        return SteamAppManifest(appID: appID, name: name, installDir: installDir,
                                stateFlags: Int(state["StateFlags"]?.string ?? "") ?? 0,
                                sizeOnDisk: Int64(state["SizeOnDisk"]?.string ?? ""))
    }

    /// Library paths listed in `steamapps/libraryfolders.vdf` (old and new formats).
    public static func libraryPaths(fromLibraryFolders text: String) throws -> [String] {
        let root = try VDFParser.parse(text)
        guard let folders = root["libraryfolders"] ?? root["LibraryFolders"] else { return [] }
        return folders.children.compactMap { entry in
            guard Int(entry.key) != nil else { return nil }
            if let path = entry.node.string { return path }
            return entry.node["path"]?.string
        }
    }
}
