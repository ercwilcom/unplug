import Foundation
import Testing
@testable import UnplugKit

private func member(_ bsdName: String, _ status: String) -> [String: Any] {
    [RaidSet.Key.bsdName: bsdName, RaidSet.Key.memberStatus: status]
}

private func plist(status: String, device: String?, members: [[String: Any]]) throws -> Data {
    var entry: [String: Any] = [RaidSet.Key.level: "Mirror", RaidSet.Key.status: status, RaidSet.Key.members: members]
    entry[RaidSet.Key.bsdName] = device
    return try PropertyListSerialization.data(
        fromPropertyList: [RaidSet.Key.sets: [entry]], format: .xml, options: 0
    )
}

private func drive(_ id: String) -> Drive {
    Drive(id: id, volumes: [])
}

@Suite struct RaidSetTests {
    @Test func onlineMirrorIsReadWithItsMembers() throws {
        let data = try plist(
            status: "Online", device: "disk8", members: [member("disk6s1", "Online"), member("disk7s1", "Online")]
        )
        let set = try #require(RaidSet.parse(data).first)
        #expect(set.level == "Mirror")
        #expect(set.isOnline)
        #expect(!set.isRebuilding)
        #expect(set.memberDisks == ["disk6", "disk7"])
        #expect(set.onlineMembers == 2)
        #expect(set.holds(drive("disk6")))
        #expect(set.holds(drive("disk8")))
        #expect(!set.holds(drive("disk9")))
    }

    @Test func degradedAndRebuildingAreTold() throws {
        let data = try plist(
            status: "Degraded", device: "disk8", members: [member("disk6s1", "Online"), member("disk7s1", "Rebuilding: 12%")]
        )
        let set = try #require(RaidSet.parse(data).first)
        #expect(!set.isOnline)
        #expect(set.isRebuilding)
        #expect(set.onlineMembers == 1)
        #expect(set.listedMembers == 2)
    }

    @Test func offlineSetHasNoDevice() throws {
        let set = try #require(RaidSet.parse(plist(status: "Offline", device: nil, members: [member("disk6s1", "Online")])).first)
        #expect(set.device == nil)
        #expect(!set.isOnline)
    }

    @Test func noSetsAndGarbageGiveNone() {
        #expect(RaidSet.parse(Data()).isEmpty)
        #expect(RaidSet.parse(Data("not a plist".utf8)).isEmpty)
    }
}

@Suite struct HealthModelTests {
    @Test func smartIsReadFromDiskutilWords() {
        #expect(SmartState(diskutilValue: "Verified") == .verified)
        #expect(SmartState(diskutilValue: "Failing") == .failing)
        #expect(SmartState(diskutilValue: "Not Supported") == .unknown)
        #expect(SmartState(diskutilValue: nil) == .unknown)
    }

    @Test func worstSmartStateWins() {
        #expect(SmartState.worst(of: [.verified, .verified]) == .verified)
        #expect(SmartState.worst(of: [.verified, .unknown]) == .unknown)
        #expect(SmartState.worst(of: [.unknown, .failing]) == .failing)
        #expect(SmartState.worst(of: []) == .unknown)
    }

    @Test func sharedContainerSpaceIsCountedOnce() {
        let shared = DiskSpace(free: 900, total: 8_000)
        #expect(DiskSpace.combined([shared, shared]) == shared)
        #expect(DiskSpace.combined([shared, DiskSpace(free: 100, total: 500)]) == DiskSpace(free: 1_000, total: 8_500))
        #expect(DiskSpace.combined([]) == nil)
    }

    @Test func failingDiskOrBrokenArrayNeedsAttention() throws {
        let broken = try #require(RaidSet.parse(plist(status: "Degraded", device: "disk8", members: [])).first)
        #expect(DriveHealth(smart: .failing, raid: nil, space: nil).needsAttention)
        #expect(DriveHealth(smart: .verified, raid: broken, space: nil).needsAttention)
        #expect(!DriveHealth(smart: .unknown, raid: nil, space: nil).needsAttention)
    }

    @Test func wholeDiskNameDropsTheSlice() {
        #expect(wholeDiskName("disk6s1") == "disk6")
        #expect(wholeDiskName("disk12") == "disk12")
        #expect(wholeDiskName("nonsense") == nil)
    }
}

@Suite struct HealthProbeTests {
    @Test func readsTheStartupDisk() throws {
        let root = Volume(bsdName: "disk0", name: "Root", path: "/", uuid: nil, isDiskImage: false)
        let space = try #require(HealthProbe.space(of: root))
        #expect(space.total > space.free)
        #expect(space.free > 0)
        #expect(HealthProbe.smartState(ofDisk: "disk0") != .failing)
        #expect(HealthProbe.smartState(ofDisk: "disk9999") == .unknown)
    }

    @Test func diskImagesGetNoHealth() {
        let image = Volume(bsdName: "disk9s1", name: "Installer", path: "/Volumes/Installer", uuid: nil, isDiskImage: true)
        #expect(HealthProbe.health(of: [Drive(id: "disk9", volumes: [image])]).isEmpty)
    }
}
