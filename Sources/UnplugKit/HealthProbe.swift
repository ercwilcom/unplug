import Foundation

/// Reads health, RAID status and free space. Blocks on `diskutil`: call it off the main thread.
public enum HealthProbe {
    static let diskutil = URL(fileURLWithPath: "/usr/sbin/diskutil")
    static let smartKey = "SMARTStatus"

    /// Disk images are left out: they have no health of their own.
    public static func health(of drives: [Drive]) -> [Drive.ID: DriveHealth] {
        let physical = drives.filter { !$0.isDiskImage }
        guard !physical.isEmpty else {
            return [:]
        }
        let sets = RaidSet.parse(run(["appleRAID", "list", "-plist"]) ?? Data())
        return Dictionary(uniqueKeysWithValues: physical.map { ($0.id, health(of: $0, sets: sets)) })
    }

    static func health(of drive: Drive, sets: [RaidSet]) -> DriveHealth {
        let raid = sets.first { $0.holds(drive) }
        let disks = raid?.memberDisks ?? [drive.id]
        return DriveHealth(
            smart: SmartState.worst(of: disks.map(smartState(ofDisk:))),
            raid: raid,
            space: DiskSpace.combined(drive.volumes.compactMap(space(of:)))
        )
    }

    static func smartState(ofDisk bsdName: String) -> SmartState {
        let plist = run(["info", "-plist", bsdName]).flatMap {
            try? PropertyListSerialization.propertyList(from: $0, format: nil)
        }
        return SmartState(diskutilValue: (plist as? [String: Any])?[smartKey] as? String)
    }

    static func space(of volume: Volume) -> DiskSpace? {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityKey, .volumeTotalCapacityKey]
        guard let values = try? URL(fileURLWithPath: volume.path).resourceValues(forKeys: keys),
              let free = values.volumeAvailableCapacity,
              let total = values.volumeTotalCapacity
        else {
            return nil
        }
        return DiskSpace(free: Int64(free), total: Int64(total))
    }

    // shortcut: waits on diskutil without a timeout; bound it if a dead disk is seen to hang it.
    private static func run(_ arguments: [String]) -> Data? {
        let process = Process()
        let output = Pipe()
        process.executableURL = diskutil
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }
}
