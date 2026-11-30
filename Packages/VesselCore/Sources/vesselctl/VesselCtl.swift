import Foundation
import VesselCore

/// Headless driver for VESSEL's core pipeline. CI uses it to prove, end to end on a real Mac,
/// that runtime download → checksum → bottle creation → Wine launch works with the app's own code.
@main
struct VesselCtl {
    static func main() async {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let command = args.first else { usage(); exit(64) }
        let paths = AppPaths.standard()
        do {
            try paths.ensureDirectories()
            let runtime = RuntimeManager(paths: paths)
            let store = BottleStore(paths: paths)
            let service = BottleService(runtime: runtime, store: store, logs: LogManager(paths: paths))
            switch command {
            case "system":
                for item in SystemCheck.run().items { print("\(item.status.rawValue.uppercased())\t\(item.title)\t\(item.detail)") }
            case "install-runtime":
                print("Installing \(runtime.manifest.displayName) into \(paths.runtimeRoot.path)")
                let printer = ProgressPrinter()
                try await runtime.install { phase in printer.report(phase) }
                print("Runtime ready: \(runtime.info()?.wineVersionString ?? "?") · DXVK installed: \(runtime.isDXVKInstalled)")
            case "verify-archive":
                guard args.count >= 2 else { usage(); exit(64) }
                try Checksum.verify(URL(fileURLWithPath: args[1]), expected: runtime.manifest.sha256, deleteOnMismatch: false)
                print("Checksum OK")
            case "wine-version":
                print(try await runtime.wineVersion(at: runtime.baseDirectory))
            case "create-bottle":
                let name = args.count >= 2 ? args[1] : "CI Bottle"
                let bottle = try store.create(name: name)
                let ready = try await service.initialize(bottle)
                let drive = store.location(of: ready).driveC
                guard FileManager.default.fileExists(atPath: drive.appendingPathComponent("windows/system32").path) else {
                    throw VesselError.runtimeBroken("wineboot did not create drive_c/windows/system32")
                }
                print("BOTTLE_ID=\(ready.id.uuidString)")
            case "run":
                guard args.count >= 3, let id = UUID(uuidString: args[1]) else { usage(); exit(64) }
                let bottle = try store.bottle(id)
                let program = URL(fileURLWithPath: args[2])
                let expectations = values(of: "--expect", in: args)
                var settings = GameSettings()
                settings.backend = GraphicsBackend(rawValue: value(of: "--backend", in: args) ?? "") ?? .wineD3D
                settings.launchArguments = value(of: "--args", in: args) ?? ""
                settings.windowMode = .fullscreen
                let process = try await service.launch(program: program, in: bottle, settings: settings,
                                                       displayName: program.deletingPathExtension().lastPathComponent)
                let timeout = Double(value(of: "--timeout", in: args) ?? "") ?? 180
                let code = await withTaskGroup(of: Int32?.self) { group -> Int32? in
                    group.addTask { await process.waitForExit() }
                    group.addTask {
                        try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                        return nil
                    }
                    let first = await group.next() ?? nil
                    group.cancelAll()
                    return first
                }
                let log = LogManager(paths: paths).read(process.logURL)
                print(log)
                guard let code else {
                    process.terminate()
                    await service.kill(bottle)
                    throw VesselError.processTimedOut(program.lastPathComponent)
                }
                print("EXIT_CODE=\(code)")
                for expect in expectations where !log.contains(expect) {
                    throw VesselError.processFailed(command: program.lastPathComponent, exitCode: code,
                                                    output: "Expected output “\(expect)” not found in log")
                }
                guard code == 0 else {
                    throw VesselError.processFailed(command: program.lastPathComponent, exitCode: code, output: "")
                }
            case "scan":
                guard args.count >= 2, let id = UUID(uuidString: args[1]) else { usage(); exit(64) }
                for game in LibraryScanner().scan(try store.location(id)) {
                    print("\(game.source.rawValue)\t\(game.name)\t\(game.executablePath)")
                }
            case "anticheat":
                guard args.count >= 2 else { usage(); exit(64) }
                print(AntiCheatDetector.scan(URL(fileURLWithPath: args[1])).summary)
            case "import-gptk":
                guard args.count >= 2 else { usage(); exit(64) }
                let info = try await GPTKImporter(paths: paths).importToolkit(from: URL(fileURLWithPath: args[1]))
                try runtime.buildMetalRuntime(gptk: info)
                print("Imported Game Porting Toolkit \(info.version)")
            case "kill-all":
                await service.killAll()
            default:
                usage(); exit(64)
            }
            exit(0)
        } catch {
            let described = VesselError.describe(error)
            FileHandle.standardError.write(Data("error: \(described.message)\n".utf8))
            if case VesselError.processFailed(_, _, let output)? = error as? VesselError, !output.isEmpty {
                FileHandle.standardError.write(Data("\(output)\n".utf8))
            }
            if let fix = described.suggestion { FileHandle.standardError.write(Data("fix: \(fix)\n".utf8)) }
            exit(1)
        }
    }

    static func value(of flag: String, in args: [String]) -> String? {
        guard let index = args.firstIndex(of: flag), index + 1 < args.count else { return nil }
        return args[index + 1]
    }

    static func values(of flag: String, in args: [String]) -> [String] {
        args.indices.compactMap { i in args[i] == flag && i + 1 < args.count ? args[i + 1] : nil }
    }

    static func usage() {
        print("""
        usage: vesselctl <command>
          system                          Print the system check
          install-runtime                 Download, verify and install the pinned Wine runtime
          verify-archive <file>           Verify a runtime archive against the pinned SHA-256
          wine-version                    Print the installed Wine version
          create-bottle [name]            Create and initialise a bottle (prints BOTTLE_ID=…)
          run <bottle-id> <exe> [--backend d3dMetal|dxvk|wineD3D] [--expect text] [--args "…"] [--timeout s]
          scan <bottle-id>                List games found in a bottle
          anticheat <folder>              Detect anti-cheat systems in a folder
          import-gptk <dmg|folder>        Import Game Porting Toolkit
          kill-all                        Stop every Wine process
        Set VESSEL_HOME to use a custom data folder.
        """)
    }
}

final class ProgressPrinter: @unchecked Sendable {
    private let lock = NSLock()
    private var lastPercent = -10

    func report(_ phase: RuntimeInstallPhase) {
        lock.lock(); defer { lock.unlock() }
        switch phase {
        case .downloading(let progress):
            let percent = Int((progress.fraction ?? 0) * 100)
            if percent >= lastPercent + 10 {
                lastPercent = percent
                print("  downloading… \(percent)% (\(progress.receivedBytes / 1_000_000) MB)")
            }
        default:
            print("  \(phase.label)…")
        }
    }
}
