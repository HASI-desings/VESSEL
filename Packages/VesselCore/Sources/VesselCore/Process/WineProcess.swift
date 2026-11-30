import Foundation

/// A launched Wine process whose output streams into a log file.
public final class WineProcess: Identifiable, @unchecked Sendable {
    public let id = UUID()
    public let name: String
    public let bottleID: UUID
    public let gameID: UUID?
    public let logURL: URL
    public let startedAt = Date()
    private let process: Process
    private let lock = NSLock()
    private var exitCode: Int32?
    private var waiters: [CheckedContinuation<Int32, Never>] = []
    private var logHandle: FileHandle?

    public var pid: Int32 { process.processIdentifier }

    public var isRunning: Bool {
        lock.lock(); defer { lock.unlock() }
        return exitCode == nil
    }

    init(name: String, bottleID: UUID, gameID: UUID?, logURL: URL, configuration: LaunchConfiguration) throws {
        self.name = name
        self.bottleID = bottleID
        self.gameID = gameID
        self.logURL = logURL
        let process = Process()
        process.executableURL = configuration.executable
        process.arguments = configuration.arguments
        process.environment = configuration.environment
        if let dir = configuration.workingDirectory, FileManager.default.fileExists(atPath: dir.path) {
            process.currentDirectoryURL = dir
        }
        let handle: FileHandle
        do {
            handle = try FileHandle(forWritingTo: logURL)
            try handle.seekToEnd()
        } catch {
            throw VesselError.fileSystem("Could not open log file \(logURL.lastPathComponent)")
        }
        process.standardOutput = handle
        process.standardError = handle
        process.standardInput = FileHandle.nullDevice
        self.process = process
        self.logHandle = handle
    }

    func start() throws {
        process.terminationHandler = { [weak self] proc in
            self?.finish(code: proc.terminationStatus)
        }
        do {
            try process.run()
        } catch {
            finish(code: -1)
            throw VesselError.processFailed(command: name, exitCode: -1, output: error.localizedDescription)
        }
    }

    private func finish(code: Int32) {
        lock.lock()
        guard exitCode == nil else { lock.unlock(); return }
        exitCode = code
        let pending = waiters
        waiters = []
        let handle = logHandle
        logHandle = nil
        lock.unlock()
        if let handle {
            let footer = "\n=== process exited with code \(code) after \(Int(Date().timeIntervalSince(startedAt)))s ===\n"
            try? handle.write(contentsOf: Data(footer.utf8))
            try? handle.close()
        }
        for waiter in pending { waiter.resume(returning: code) }
    }

    /// Suspends until the process exits and returns its exit code.
    public func waitForExit() async -> Int32 {
        await withCheckedContinuation { continuation in
            lock.lock()
            if let exitCode {
                lock.unlock()
                continuation.resume(returning: exitCode)
            } else {
                waiters.append(continuation)
                lock.unlock()
            }
        }
    }

    /// Like `waitForExit`, but terminates the process if the awaiting task is cancelled.
    public func waitForExitTerminatingOnCancel() async -> Int32 {
        await withTaskCancellationHandler {
            await waitForExit()
        } onCancel: {
            self.terminate()
        }
    }

    public func terminate() {
        if process.isRunning { process.terminate() }
    }
}

/// Tracks every Wine process VESSEL started so it can report play state and clean up.
public actor ProcessTracker {
    public static let shared = ProcessTracker()
    private var running: [UUID: WineProcess] = [:]

    public init() {}

    public func register(_ process: WineProcess) {
        running[process.id] = process
    }

    public func remove(_ id: UUID) {
        running[id] = nil
    }

    public func all() -> [WineProcess] {
        Array(running.values)
    }

    public func processes(forGame gameID: UUID) -> [WineProcess] {
        running.values.filter { $0.gameID == gameID && $0.isRunning }
    }

    public func processes(forBottle bottleID: UUID) -> [WineProcess] {
        running.values.filter { $0.bottleID == bottleID && $0.isRunning }
    }

    public func terminateAll() {
        for process in running.values { process.terminate() }
    }
}
