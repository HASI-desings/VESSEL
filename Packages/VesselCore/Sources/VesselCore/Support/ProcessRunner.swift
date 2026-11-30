import Foundation

public struct ProcessResult: Sendable, Equatable {
    public let exitCode: Int32
    public let output: String
    public var succeeded: Bool { exitCode == 0 }
}

/// Runs short-lived helper commands (tar, hdiutil, wineboot, reg …) asynchronously.
///
/// Output is captured through a file rather than a pipe: Wine forks a long-lived
/// `wineserver` that inherits stdout, so reading a pipe to EOF would hang until it exits.
public enum ProcessRunner {
    public static func run(
        _ executable: URL,
        arguments: [String] = [],
        environment: [String: String]? = nil,
        currentDirectory: URL? = nil,
        timeout: TimeInterval? = nil,
        logFile: URL? = nil
    ) async throws -> ProcessResult {
        guard FileManager.default.isExecutableFile(atPath: executable.path) else {
            throw VesselError.executableNotFound(executable.path)
        }
        let outputURL = logFile ?? FileManager.default.temporaryDirectory
            .appendingPathComponent("vessel-\(UUID().uuidString).out")
        if !FileManager.default.fileExists(atPath: outputURL.path) {
            FileManager.default.createFile(atPath: outputURL.path, contents: nil)
        }
        let handle: FileHandle
        do {
            handle = try FileHandle(forWritingTo: outputURL)
            try handle.seekToEnd()
        } catch {
            throw VesselError.fileSystem("Could not open output file \(outputURL.lastPathComponent).")
        }
        defer {
            try? handle.close()
            if logFile == nil { try? FileManager.default.removeItem(at: outputURL) }
        }

        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        if let environment { process.environment = environment }
        if let currentDirectory { process.currentDirectoryURL = currentDirectory }
        process.standardOutput = handle
        process.standardError = handle
        process.standardInput = FileHandle.nullDevice

        let state = RunState()
        let box = ProcessBox(process)
        let commandName = ([executable.lastPathComponent] + arguments.prefix(2)).joined(separator: " ")

        let exitCode: Int32 = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int32, Error>) in
                process.terminationHandler = { proc in
                    state.finish()
                    continuation.resume(returning: proc.terminationStatus)
                }
                do {
                    try process.run()
                } catch {
                    process.terminationHandler = nil
                    continuation.resume(throwing: VesselError.processFailed(
                        command: commandName, exitCode: -1, output: error.localizedDescription))
                    return
                }
                if let timeout {
                    Task.detached {
                        try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                        if state.markTimedOutIfRunning() { box.terminate() }
                    }
                }
            }
        } onCancel: {
            box.terminate()
        }

        try Task.checkCancellation()
        if state.timedOut { throw VesselError.processTimedOut(commandName) }
        try? handle.synchronize()
        let data = (try? Data(contentsOf: outputURL)) ?? Data()
        let text = String(decoding: data, as: UTF8.self)
        return ProcessResult(exitCode: exitCode, output: text)
    }

    /// Runs and throws `processFailed` on a non-zero exit code.
    @discardableResult
    public static func checked(
        _ executable: URL,
        arguments: [String] = [],
        environment: [String: String]? = nil,
        currentDirectory: URL? = nil,
        timeout: TimeInterval? = nil
    ) async throws -> ProcessResult {
        let result = try await run(executable, arguments: arguments, environment: environment,
                                   currentDirectory: currentDirectory, timeout: timeout)
        guard result.succeeded else {
            let name = ([executable.lastPathComponent] + arguments.prefix(2)).joined(separator: " ")
            throw VesselError.processFailed(command: name, exitCode: result.exitCode,
                                            output: String(result.output.suffix(4000)))
        }
        return result
    }
}

private final class RunState: @unchecked Sendable {
    private let lock = NSLock()
    private var finished = false
    private var didTimeOut = false

    func finish() {
        lock.lock(); finished = true; lock.unlock()
    }

    func markTimedOutIfRunning() -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard !finished else { return false }
        didTimeOut = true
        return true
    }

    var timedOut: Bool {
        lock.lock(); defer { lock.unlock() }
        return didTimeOut
    }
}

/// Lets a `Process` be referenced from `@Sendable` cancellation/timeout closures.
final class ProcessBox: @unchecked Sendable {
    let process: Process
    init(_ process: Process) { self.process = process }
    func terminate() {
        if process.isRunning { process.terminate() }
    }
}
