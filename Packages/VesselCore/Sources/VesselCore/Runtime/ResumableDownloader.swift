import Foundation

public struct DownloadProgress: Sendable, Equatable {
    public let receivedBytes: Int64
    public let totalBytes: Int64?
    public let bytesPerSecond: Double

    public init(receivedBytes: Int64, totalBytes: Int64?, bytesPerSecond: Double) {
        self.receivedBytes = receivedBytes
        self.totalBytes = totalBytes
        self.bytesPerSecond = bytesPerSecond
    }

    public var fraction: Double? {
        guard let totalBytes, totalBytes > 0 else { return nil }
        return min(1, Double(receivedBytes) / Double(totalBytes))
    }
}

/// HTTP download that survives app restarts: bytes stream into `<destination>.part`
/// and a later call resumes with a `Range` request. Transient failures retry with backoff.
public final class ResumableDownloader: @unchecked Sendable {
    public let maxAttempts: Int
    private let configuration: URLSessionConfiguration

    public init(maxAttempts: Int = 4, configuration: URLSessionConfiguration = .default) {
        self.maxAttempts = maxAttempts
        let config = (configuration.copy() as? URLSessionConfiguration) ?? .default
        config.httpAdditionalHeaders = ["User-Agent": AppIdentity.userAgent]
        config.timeoutIntervalForRequest = 60
        self.configuration = config
    }

    public static func partURL(for destination: URL) -> URL {
        destination.appendingPathExtension("part")
    }

    /// Downloads `url` to `destination`. Returns immediately when `destination` already exists.
    public func download(
        from url: URL,
        to destination: URL,
        expectedSize: Int64? = nil,
        progress: @escaping @Sendable (DownloadProgress) -> Void
    ) async throws -> URL {
        let fm = FileManager.default
        if fm.fileExists(atPath: destination.path) { return destination }
        do {
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        } catch {
            throw VesselError.fileSystem("Could not create the downloads folder.")
        }
        let part = Self.partURL(for: destination)
        var lastError: Error = VesselError.network("Unknown error")

        for attempt in 1...max(1, maxAttempts) {
            try Task.checkCancellation()
            do {
                try await runOnce(url: url, part: part, expectedSize: expectedSize, progress: progress)
                if fm.fileExists(atPath: destination.path) { try? fm.removeItem(at: destination) }
                do {
                    try fm.moveItem(at: part, to: destination)
                } catch {
                    throw VesselError.fileSystem("Could not finalise the download: \(error.localizedDescription)")
                }
                return destination
            } catch is CancellationError {
                throw VesselError.downloadCancelled
            } catch VesselError.downloadCancelled {
                throw VesselError.downloadCancelled
            } catch let error as VesselError {
                lastError = error
                if case .httpStatus(let code, _) = error, (400..<500).contains(code), code != 408, code != 429 {
                    throw error // permanent client error, retrying will not help
                }
            } catch {
                lastError = VesselError.network(error.localizedDescription)
            }
            if attempt < maxAttempts {
                let delay = UInt64(pow(2.0, Double(attempt - 1)) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: delay)
            }
        }
        throw lastError
    }

    private func runOnce(url: URL, part: URL, expectedSize: Int64?,
                         progress: @escaping @Sendable (DownloadProgress) -> Void) async throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: part.path) { fm.createFile(atPath: part.path, contents: nil) }
        let existing = ((try? fm.attributesOfItem(atPath: part.path))?[.size] as? NSNumber)?.int64Value ?? 0
        if let expectedSize, existing == expectedSize { return } // already complete

        var request = URLRequest(url: url)
        if existing > 0 { request.setValue("bytes=\(existing)-", forHTTPHeaderField: "Range") }

        let task = DownloadTask(part: part, offset: existing, expectedSize: expectedSize, progress: progress)
        let session = URLSession(configuration: configuration, delegate: task, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        try await task.run(session: session, request: request)
    }
}

/// One HTTP attempt. Delegate callbacks arrive on URLSession's serial delegate queue.
private final class DownloadTask: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let part: URL
    private var offset: Int64
    private let expectedSize: Int64?
    private let progress: @Sendable (DownloadProgress) -> Void
    private let lock = NSLock()
    private var handle: FileHandle?
    private var received: Int64 = 0
    private var total: Int64?
    private var continuation: CheckedContinuation<Void, Error>?
    private var failure: Error?
    private var dataTask: URLSessionDataTask?
    private var startedAt = Date()
    private var lastReport = Date.distantPast

    init(part: URL, offset: Int64, expectedSize: Int64?, progress: @escaping @Sendable (DownloadProgress) -> Void) {
        self.part = part
        self.offset = offset
        self.expectedSize = expectedSize
        self.progress = progress
    }

    func run(session: URLSession, request: URLRequest) async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                lock.lock()
                continuation = cont
                let task = session.dataTask(with: request)
                dataTask = task
                startedAt = Date()
                let alreadyCancelled = failure is CancellationError
                lock.unlock()
                task.resume()
                if alreadyCancelled { task.cancel() }
            }
        } onCancel: {
            self.cancel()
        }
    }

    private func cancel() {
        lock.lock()
        failure = CancellationError()
        let task = dataTask
        lock.unlock()
        task?.cancel()
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard let http = response as? HTTPURLResponse else {
            completionHandler(.allow)
            return
        }
        lock.lock()
        defer { lock.unlock() }
        do {
            switch http.statusCode {
            case 206:
                break
            case 200:
                offset = 0 // server ignored the Range header: restart cleanly
            case 416:
                // Requested range not satisfiable → the part file already holds everything.
                completionHandler(.cancel)
                failure = nil
                return
            default:
                failure = VesselError.httpStatus(http.statusCode, response.url ?? part)
                completionHandler(.cancel)
                return
            }
            let fileHandle = try FileHandle(forWritingTo: part)
            if offset == 0 { try fileHandle.truncate(atOffset: 0) }
            try fileHandle.seek(toOffset: UInt64(offset))
            handle = fileHandle
            let length = http.expectedContentLength
            total = length > 0 ? offset + length : expectedSize
            completionHandler(.allow)
        } catch {
            failure = VesselError.fileSystem("Could not write the download: \(error.localizedDescription)")
            completionHandler(.cancel)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock()
        do {
            try handle?.write(contentsOf: data)
        } catch {
            failure = VesselError.fileSystem("Disk write failed: \(error.localizedDescription)")
            lock.unlock()
            dataTask.cancel()
            return
        }
        received += Int64(data.count)
        let now = Date()
        let shouldReport = now.timeIntervalSince(lastReport) > 0.1
        if shouldReport { lastReport = now }
        let snapshot = DownloadProgress(
            receivedBytes: offset + received,
            totalBytes: total,
            bytesPerSecond: Double(received) / max(0.001, now.timeIntervalSince(startedAt)))
        lock.unlock()
        if shouldReport { progress(snapshot) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        var redirected = request
        if let range = task.originalRequest?.value(forHTTPHeaderField: "Range") {
            redirected.setValue(range, forHTTPHeaderField: "Range")
        }
        completionHandler(redirected)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        try? handle?.synchronize()
        try? handle?.close()
        handle = nil
        let stored = failure
        let cont = continuation
        continuation = nil
        let final = DownloadProgress(receivedBytes: offset + received, totalBytes: total, bytesPerSecond: 0)
        lock.unlock()

        if let stored {
            cont?.resume(throwing: stored)
        } else if let error {
            let ns = error as NSError
            if ns.domain == NSURLErrorDomain, ns.code == NSURLErrorCancelled {
                // Cancelled by us after a 416 (complete) — treat as success.
                cont?.resume(returning: ())
            } else {
                cont?.resume(throwing: VesselError.network(error.localizedDescription))
            }
        } else {
            progress(final)
            cont?.resume(returning: ())
        }
    }
}
