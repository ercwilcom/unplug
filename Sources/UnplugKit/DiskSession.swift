import DiskArbitration
import Foundation

/// The one DiskArbitration session: lists drives, watches them change, unmounts, ejects and mounts.
public final class DiskSession: @unchecked Sendable {
    static let defaultTimeoutSeconds = 10
    public static let defaultTimeout: Duration = .seconds(defaultTimeoutSeconds)

    private let session: DASession
    private let queue = DispatchQueue(label: "unplug.disks")
    private var onChange: (@Sendable () -> Void)?

    public init?() {
        guard let created = DASessionCreate(kCFAllocatorDefault) else {
            return nil
        }
        session = created
        DASessionSetDispatchQueue(created, queue)
    }

    deinit {
        DASessionSetDispatchQueue(session, nil)
    }

    // MARK: Listing

    public func drives() -> [Drive] {
        groupDrives(Self.mountPoints().compactMap(physicalAndVolume))
    }

    /// Read from the kernel each time: FileManager's list lags behind a mount that just happened.
    static func mountPoints() -> [URL] {
        var mounts: UnsafeMutablePointer<statfs>?
        let count = getmntinfo_r_np(&mounts, MNT_NOWAIT)
        guard count > 0, let mounts else {
            return []
        }
        defer { free(mounts) }
        return UnsafeBufferPointer(start: mounts, count: Int(count)).compactMap { mount in
            string(fromCArray: mount.f_mntonname).map { URL(fileURLWithPath: $0, isDirectory: true) }
        }
    }

    private func physicalAndVolume(_ url: URL) -> (physical: String, volume: Volume)? {
        guard let disk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, url as CFURL),
              let description = DADiskCopyDescription(disk) as? [String: Any],
              let volume = VolumeClassifier.volume(from: description),
              let physical = PhysicalDisk.wholeBSDName(of: disk)
        else {
            return nil
        }
        return (physical, volume)
    }

    // MARK: Watching

    /// Calls `handler` on a background queue whenever a disk appears, disappears, mounts or unmounts.
    @preconcurrency
    public func watch(_ handler: @escaping @Sendable () -> Void) {
        queue.sync { onChange = handler }
        let context = Unmanaged.passUnretained(self).toOpaque()
        DARegisterDiskAppearedCallback(session, nil, diskAppeared, context)
        DARegisterDiskDisappearedCallback(session, nil, diskAppeared, context)
        let keys = [kDADiskDescriptionVolumePathKey] as CFArray
        DARegisterDiskDescriptionChangedCallback(session, nil, keys, diskChanged, context)
    }

    func notifyChange() {
        onChange?()
    }

    // MARK: Actions

    /// Unmounts every volume on the drive, then ejects the physical device.
    public func eject(_ drive: Drive, timeout: Duration = defaultTimeout) async throws {
        try await unmount(drive, timeout: timeout)
        let physical = try disk(named: drive.id)
        try await awaitDiskRequest(timeout: timeout, on: queue) { context in
            DADiskEject(physical, DADiskEjectOptions(kDADiskEjectOptionDefault), daCompletion, context)
        }
    }

    /// Unmounts every volume on the drive and leaves the device attached, so it can be mounted again.
    public func unmount(_ drive: Drive, timeout: Duration = defaultTimeout) async throws {
        for whole in try containerDisks(of: drive) {
            try await awaitDiskRequest(timeout: timeout, on: queue) { context in
                DADiskUnmount(whole, DADiskUnmountOptions(kDADiskUnmountOptionWhole), daCompletion, context)
            }
        }
    }

    /// Mounts one volume again by BSD name, e.g. after wake.
    public func mount(bsdName: String, timeout: Duration = defaultTimeout) async throws {
        let volume = try disk(named: bsdName)
        try await awaitDiskRequest(timeout: timeout, on: queue) { context in
            DADiskMount(volume, nil, DADiskMountOptions(kDADiskMountOptionDefault), daCompletion, context)
        }
    }

    /// The whole disks holding the drive's volumes: the synthesized container for APFS, the device otherwise.
    private func containerDisks(of drive: Drive) throws -> [DADisk] {
        var seen = Set<String>()
        var wholes: [DADisk] = []
        for volume in drive.volumes {
            guard let whole = DADiskCopyWholeDisk(try disk(named: volume.bsdName)),
                  let name = DADiskGetBSDName(whole).map({ String(cString: $0) })
            else {
                throw DiskFailure(kind: .notFound)
            }
            if seen.insert(name).inserted {
                wholes.append(whole)
            }
        }
        return wholes
    }

    private func disk(named bsdName: String) throws -> DADisk {
        guard let disk = DADiskCreateFromBSDName(kCFAllocatorDefault, session, bsdName) else {
            throw DiskFailure(kind: .notFound)
        }
        return disk
    }
}

private let diskAppeared: DADiskAppearedCallback = { _, context in
    guard let context else {
        return
    }
    Unmanaged<DiskSession>.fromOpaque(context).takeUnretainedValue().notifyChange()
}

private let diskChanged: DADiskDescriptionChangedCallback = { _, _, context in
    guard let context else {
        return
    }
    Unmanaged<DiskSession>.fromOpaque(context).takeUnretainedValue().notifyChange()
}
