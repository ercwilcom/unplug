import DiskArbitration
import Foundation
import Testing
@testable import UnplugKit

private typealias Key = VolumeClassifier.Key

private func description(path: String, isInternal: Bool = false, isNetwork: Bool = false) -> [String: Any] {
    [
        Key.path: URL(fileURLWithPath: path),
        Key.bsdName: "disk9s1",
        Key.name: "Backup",
        Key.deviceInternal: isInternal,
        Key.network: isNetwork,
        Key.deviceProtocol: "USB",
        Key.uuid: CFUUIDCreateFromString(nil, "6CADE547-221C-467D-885A-84363CD32CB8" as CFString) as Any
    ]
}

@Suite struct ClassifierTests {
    @Test func externalVolumeIsShown() throws {
        let volume = try #require(VolumeClassifier.volume(from: description(path: "/Volumes/Backup")))
        #expect(volume.name == "Backup")
        #expect(volume.uuid == "6CADE547-221C-467D-885A-84363CD32CB8")
        #expect(!volume.isDiskImage)
    }

    @Test func internalNetworkAndHiddenVolumesAreNot() {
        #expect(VolumeClassifier.volume(from: description(path: "/Volumes/Recovery", isInternal: true)) == nil)
        #expect(VolumeClassifier.volume(from: description(path: "/Volumes/Share", isNetwork: true)) == nil)
        #expect(VolumeClassifier.volume(from: description(path: "/Library/Developer/Sim")) == nil)
        #expect(VolumeClassifier.volume(from: description(path: "/")) == nil)
    }

    @Test func diskImageIsRecognised() throws {
        var image = description(path: "/Volumes/Installer")
        image[Key.deviceProtocol] = "Virtual Interface"
        #expect(try #require(VolumeClassifier.volume(from: image)).isDiskImage)
    }

    @Test func uuidAcceptsStringsAndRejectsOtherTypes() {
        #expect(VolumeClassifier.uuidString("abc") == "abc")
        #expect(VolumeClassifier.uuidString(42) == nil)
        #expect(VolumeClassifier.uuidString(nil) == nil)
    }
}

private func volume(_ name: String, uuid: String? = nil, image: Bool = false) -> Volume {
    Volume(bsdName: "\(name)-bsd", name: name, path: "/Volumes/\(name)", uuid: uuid, isDiskImage: image)
}

@Suite struct DriveTests {
    @Test func groupsVolumesByPhysicalDiskInNameOrder() {
        let drives = groupDrives([
            ("disk4", volume("Zeta")),
            ("disk6", volume("Photos")),
            ("disk4", volume("Alpha"))
        ])
        #expect(drives.map(\.id) == ["disk4", "disk6"])
        #expect(drives[0].name == "Alpha, Zeta")
    }

    @Test func sleepSkipsImagesAndKeptDrives() {
        let usb = Drive(id: "disk4", volumes: [volume("Backup", uuid: "A")])
        let image = Drive(id: "disk5", volumes: [volume("Installer", image: true)])
        #expect(SleepCoordinator.takesPartInSleep(usb, keepMounted: [], includeImages: false))
        #expect(!SleepCoordinator.takesPartInSleep(usb, keepMounted: ["A"], includeImages: false))
        #expect(!SleepCoordinator.takesPartInSleep(image, keepMounted: [], includeImages: false))
        #expect(SleepCoordinator.takesPartInSleep(image, keepMounted: [], includeImages: true))
    }
}

@Suite struct PrefsTests {
    @Test func toggleKeepMountedAddsAndRemovesEveryVolume() {
        let drive = Drive(id: "disk4", volumes: [volume("A", uuid: "1"), volume("B", uuid: "2")])
        var prefs = Prefs()
        prefs.toggleKeepMounted(drive)
        #expect(prefs.keepMounted == ["1", "2"])
        #expect(prefs.keepsMounted(drive))
        prefs.toggleKeepMounted(drive)
        #expect(prefs.keepMounted.isEmpty)
    }

    @Test func roundTripsThroughDefaults() throws {
        let suite = "unplug.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(Prefs.load(from: defaults) == Prefs())
        var prefs = Prefs()
        prefs.unmountOnSleep = false
        prefs.keepMounted = ["X"]
        prefs.save(to: defaults)
        #expect(Prefs.load(from: defaults) == prefs)
    }
}

@Suite struct FailureTests {
    @Test func busyStatusesAreBusy() {
        for status in DiskFailure.busyStatuses {
            let dissenter = DADissenterCreate(kCFAllocatorDefault, status, nil)
            #expect(DiskFailure(dissenter: dissenter).kind == .busy)
        }
        let other = DADissenterCreate(kCFAllocatorDefault, Int32(truncatingIfNeeded: kDAReturnNotPermitted), nil)
        #expect(DiskFailure(dissenter: other).kind == .other)
    }

    @Test func durationConvertsToSeconds() {
        #expect(Duration.milliseconds(1500).timeInterval == 1.5)
    }
}
