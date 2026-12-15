import Foundation

/// A drive that would not let go, and who was holding it.
public struct EjectFailure: Equatable, Sendable {
    public let drive: Drive
    public let failure: DiskFailure
    public let holders: [Holder]

    public init(drive: Drive, failure: DiskFailure, holders: [Holder]) {
        self.drive = drive
        self.failure = failure
        self.holders = holders
    }
}

/// Unmounts drives before sleep, in parallel and within a budget, and mounts the same volumes after wake.
public actor SleepCoordinator {
    static let sleepBudgetSeconds = 20
    /// macOS sleeps anyway about 30 s after will-sleep; finish well inside that.
    public static let sleepBudget: Duration = .seconds(sleepBudgetSeconds)

    private let session: DiskSession
    private var unmountedVolumes: [String] = []

    /// Works through `session`; remembers what it unmounted until the next wake.
    public init(session: DiskSession) {
        self.session = session
    }

    /// Whether a drive is unmounted on sleep: a physical disk the person has not asked to keep mounted.
    public static func takesPartInSleep(_ drive: Drive, keepMounted: Set<String>, includeImages: Bool) -> Bool {
        let isEligibleKind = includeImages || !drive.isDiskImage
        return isEligibleKind && drive.uuids.isDisjoint(with: keepMounted)
    }

    /// Disk images are left alone by default: they hold no hardware that can be unplugged mid-write.
    public func prepareForSleep(
        keepMounted: Set<String>,
        includeImages: Bool = false,
        budget: Duration = sleepBudget
    ) async -> [EjectFailure] {
        let drives = session.drives().filter {
            Self.takesPartInSleep($0, keepMounted: keepMounted, includeImages: includeImages)
        }
        let results = await unmountAll(drives, budget: budget)
        unmountedVolumes = results.filter { $0.failure == nil }.flatMap { $0.drive.volumes.map(\.bsdName) }
        return results.compactMap(\.failure)
    }

    /// Mounts what sleep unmounted. Volumes unplugged while asleep are skipped quietly.
    public func restoreAfterWake() async -> [String] {
        let volumes = unmountedVolumes
        unmountedVolumes = []
        var failed: [String] = []
        for bsdName in volumes {
            do {
                try await session.mount(bsdName: bsdName)
            } catch let failure as DiskFailure where failure.kind == .notFound {
                continue
            } catch {
                failed.append(bsdName)
            }
        }
        return failed
    }

    private struct Outcome: Sendable {
        let drive: Drive
        let failure: EjectFailure?
    }

    private func unmountAll(_ drives: [Drive], budget: Duration) async -> [Outcome] {
        let disks = session
        return await withTaskGroup(of: Outcome.self) { group in
            for drive in drives {
                group.addTask {
                    do {
                        try await disks.unmount(drive, timeout: budget)
                        return Outcome(drive: drive, failure: nil)
                    } catch {
                        return Outcome(drive: drive, failure: explain(error, drive: drive))
                    }
                }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
    }
}

/// Turns an error into a failure that names who holds the drive, when it is busy.
public func explain(_ error: Error, drive: Drive) -> EjectFailure {
    let failure = error as? DiskFailure ?? DiskFailure(kind: .other, message: "\(error)")
    let holders = failure.kind == .busy ? Holders.find(onVolumes: drive.volumes.map(\.path)) : []
    return EjectFailure(drive: drive, failure: failure, holders: holders)
}
