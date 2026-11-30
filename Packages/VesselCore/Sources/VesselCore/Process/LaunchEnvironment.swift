import Foundation

/// Everything needed to spawn one Wine process. Pure data — easy to test and to log.
public struct LaunchConfiguration: Sendable, Equatable {
    public var executable: URL
    public var arguments: [String]
    public var environment: [String: String]
    public var workingDirectory: URL?

    public var commandLine: String {
        ([executable.path] + arguments).map(ArgumentParser.quoteIfNeeded).joined(separator: " ")
    }
}

public enum ProgramKind: String, Sendable {
    case exe, msi, bat, lnk

    public init?(url: URL) {
        switch url.pathExtension.lowercased() {
        case "exe", "com": self = .exe
        case "msi": self = .msi
        case "bat", "cmd": self = .bat
        case "lnk": self = .lnk
        default: return nil
        }
    }
}

public enum LaunchEnvironment {
    /// Host variables Wine needs; everything else is dropped for reproducible launches.
    public static let passthroughKeys = ["PATH", "HOME", "USER", "LOGNAME", "SHELL", "TMPDIR", "LANG", "LC_ALL", "__CF_USER_TEXT_ENCODING"]

    public static func base(from host: [String: String]) -> [String: String] {
        var env: [String: String] = [:]
        for key in passthroughKeys { if let value = host[key] { env[key] = value } }
        if env["PATH"] == nil { env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin" }
        return env
    }

    /// Variables shared by every Wine invocation in a bottle (tools, installers, games).
    public static func wineEnvironment(wine: URL, prefix: URL, host: [String: String],
                                       backend: GraphicsBackend, verbose: Bool = false) -> [String: String] {
        var env = base(from: host)
        let runtime = wine.deletingLastPathComponent().deletingLastPathComponent()
        env["WINEPREFIX"] = prefix.path
        env["WINEDEBUG"] = verbose ? "warn+all,+loaddll,+seh" : "fixme-all"
        env["PATH"] = runtime.appendingPathComponent("bin").path + ":" + (env["PATH"] ?? "/usr/bin:/bin")
        if backend == .dxvk {
            // DXVK-macOS ships d3d11/d3d10core only; Wine's dxgi must enumerate the GPU via Vulkan.
            env["WINE_D3D_CONFIG"] = "renderer=vulkan"
            env["WINEDLLOVERRIDES"] = "d3d11,d3d10core=n,b"
            env["DXVK_ASYNC"] = "1"
        }
        if backend == .wineD3D {
            // The pinned Gcenx build is compiled without OpenGL, so WineD3D's default GL renderer
            // cannot create Direct3D 10/11 devices ("DX11 feature level 10.0 is required").
            // Its Vulkan renderer (via MoltenVK) works instead.
            env["WINE_D3D_CONFIG"] = "renderer=vulkan"
        }
        if backend == .d3dMetal {
            let lib = runtime.appendingPathComponent("lib")
            env["DYLD_FALLBACK_LIBRARY_PATH"] = [lib.appendingPathComponent("external").path, lib.path, "/usr/lib"]
                .joined(separator: ":")
        }
        return env
    }

    /// Builds the full launch for a game or program.
    ///
    /// - `windowed` mode wraps the program in a Wine virtual desktop (`explorer /desktop=…`).
    /// - Per-game custom variables are applied last so power users can override anything.
    public static func build(wine: URL, prefix: URL, program: URL, settings: GameSettings,
                             effectiveBackend: GraphicsBackend, host: [String: String],
                             desktopName: String = AppIdentity.name,
                             screenResolution: String? = nil) -> LaunchConfiguration {
        var env = wineEnvironment(wine: wine, prefix: prefix, host: host,
                                  backend: effectiveBackend, verbose: settings.verboseLogging)
        if settings.esync { env["WINEESYNC"] = "1" }
        if settings.msync { env["WINEMSYNC"] = "1" }
        if settings.metalHUD { env["MTL_HUD_ENABLED"] = "1" }
        if settings.advertiseAVX { env["ROSETTA_ADVERTISE_AVX"] = "1" }
        for (key, value) in settings.environment {
            let k = key.trimmingCharacters(in: .whitespaces)
            guard !k.isEmpty, k.range(of: "^[A-Za-z_][A-Za-z0-9_]*$", options: .regularExpression) != nil else { continue }
            env[k] = value
        }

        var programArgs: [String]
        switch ProgramKind(url: program) {
        case .msi: programArgs = ["msiexec", "/i", program.path]
        case .bat: programArgs = ["cmd", "/c", program.path]
        case .lnk: programArgs = ["start", "/wait", "/unix", program.path]
        case .exe, .none: programArgs = [program.path]
        }
        programArgs += ArgumentParser.split(settings.launchArguments)

        let arguments: [String]
        let safeName = desktopName.replacingOccurrences(of: ",", with: " ")
        switch settings.windowMode {
        case .windowed:
            arguments = ["explorer", "/desktop=\(safeName),\(settings.sanitizedResolution)"] + programArgs
        case .desktop:
            let size = screenResolution ?? settings.sanitizedResolution
            arguments = ["explorer", "/desktop=\(safeName),\(size)"] + programArgs
        case .fullscreen:
            arguments = programArgs
        }
        let workingDirectory = program.deletingLastPathComponent()
        return LaunchConfiguration(executable: wine, arguments: arguments, environment: env,
                                   workingDirectory: workingDirectory)
    }
}

/// Splits the "launch arguments" field on whitespace, honouring single and double quotes.
/// Backslashes are kept literally because Windows paths use them.
public enum ArgumentParser {
    public static func split(_ input: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inSingle = false, inDouble = false, hasToken = false
        for ch in input {
            switch ch {
            case "'" where !inDouble:
                inSingle.toggle(); hasToken = true
            case "\"" where !inSingle:
                inDouble.toggle(); hasToken = true
            case " ", "\t", "\n":
                if inSingle || inDouble {
                    current.append(ch)
                } else if hasToken {
                    result.append(current); current = ""; hasToken = false
                }
            default:
                current.append(ch); hasToken = true
            }
        }
        if hasToken { result.append(current) }
        return result
    }

    public static func quoteIfNeeded(_ arg: String) -> String {
        guard arg.isEmpty || arg.contains(where: { " \t\"'\\$`".contains($0) }) else { return arg }
        return "'" + arg.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
