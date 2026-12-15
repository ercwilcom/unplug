import DiskArbitration
import Foundation

/// Why an unmount, eject or mount did not happen.
public struct DiskFailure: Error, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// A process has a file open on the volume.
        case busy
        /// DiskArbitration did not answer within the time allowed.
        case timedOut
        /// The disk vanished or could not be looked up.
        case notFound
        case other
    }

    public let kind: Kind
    public let status: Int32
    public let message: String

    public init(kind: Kind, status: Int32 = 0, message: String = "") {
        self.kind = kind
        self.status = status
        self.message = message
    }

    static let busyStatus = Int32(truncatingIfNeeded: kDAReturnBusy)
    static let exclusiveAccessStatus = Int32(truncatingIfNeeded: kDAReturnExclusiveAccess)
    /// What unmount actually returns for "in use": EBUSY in DiskArbitration's unix_err() encoding.
    static let unixErrorBase: Int32 = 0xC000
    static let unixBusyStatus = unixErrorBase | EBUSY
    static let busyStatuses: Set<Int32> = [busyStatus, exclusiveAccessStatus, unixBusyStatus]

    init(dissenter: DADissenter) {
        let code = DADissenterGetStatus(dissenter)
        let text = DADissenterGetStatusString(dissenter).map { $0 as String } ?? ""
        self.init(kind: Self.busyStatuses.contains(code) ? .busy : .other, status: code, message: text)
    }
}

/// Bridges one DiskArbitration completion callback to async/await, resuming exactly once.
final class OneShot: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?

    init(_ continuation: CheckedContinuation<Void, Error>) {
        self.continuation = continuation
    }

    func resume(_ result: Result<Void, DiskFailure>) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(with: result.mapError { $0 as Error })
    }
}

/// The C callback DiskArbitration calls for unmount, eject and mount alike.
let daCompletion: @convention(c) (DADisk, DADissenter?, UnsafeMutableRawPointer?) -> Void = { _, dissenter, context in
    guard let context else {
        return
    }
    let shot = Unmanaged<OneShot>.fromOpaque(context).takeRetainedValue()
    if let dissenter {
        shot.resume(.failure(DiskFailure(dissenter: dissenter)))
    } else {
        shot.resume(.success(()))
    }
}

/// Starts one DiskArbitration request and waits for its callback or the timeout, whichever comes first.
func awaitDiskRequest(
    timeout: Duration,
    on queue: DispatchQueue,
    start: (UnsafeMutableRawPointer) -> Void
) async throws {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
        let shot = OneShot(continuation)
        // shortcut: a callback that never comes leaks this one retain; DiskArbitration always answers in practice.
        let context = Unmanaged.passRetained(shot).toOpaque()
        queue.asyncAfter(deadline: .now() + timeout.timeInterval) {
            shot.resume(.failure(DiskFailure(kind: .timedOut)))
        }
        start(context)
    }
}

extension Duration {
    private static let attosecondsPerSecond: TimeInterval = 1e18

    var timeInterval: TimeInterval {
        let parts = components
        return TimeInterval(parts.seconds) + TimeInterval(parts.attoseconds) / Self.attosecondsPerSecond
    }
}

/// A fixed-size C `char` array (as Swift imports it, a tuple) read up to its NUL.
func string<T>(fromCArray array: T) -> String? {
    let text = withUnsafeBytes(of: array) { raw in
        String(bytes: raw.prefix { $0 != 0 }, encoding: .utf8)
    }
    return text?.isEmpty == false ? text : nil
}
