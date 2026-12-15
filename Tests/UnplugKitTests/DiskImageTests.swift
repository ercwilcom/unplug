import Foundation
import Testing
@testable import UnplugKit

/// Real DiskArbitration round trips on disk images this test creates and removes.
/// Drives that are not the test's own are always kept out of the sleep path.
@Suite(.serialized) struct DiskImageTests {
    @Test(arguments: ["APFS", "HFS+"]) func unmountMountAndEject(fs: String) async throws {
        let image = try TestImage(fs: fs)
        defer { image.remove() }
        let session = try #require(DiskSession())
        let drive = try #require(image.drive(in: session))
        // APFS volumes sit on a synthesized container; the drive must be the physical store under it.
        let container = try #require(drive.volumes.first.map { wholeDisk(of: $0.bsdName) })
        #expect((drive.id != container) == (fs == "APFS"))
        try await session.unmount(drive)
        #expect(image.drive(in: session) == nil)
        try await session.mount(bsdName: drive.volumes[0].bsdName)
        #expect(await image.settles(in: session, mounted: true))
        try await session.eject(drive)
        #expect(image.drive(in: session) == nil)
    }

    @Test func watchReportsAnImageAppearing() async throws {
        let session = try #require(DiskSession())
        let events = Events()
        session.watch { events.add("change") }
        let image = try TestImage(fs: "HFS+")
        defer { image.remove() }
        #expect(await image.settles(in: session, mounted: true))
        #expect(!events.list.isEmpty)
    }

    @Test func busyEjectNamesTheHolder() async throws {
        let image = try TestImage(fs: "HFS+")
        defer { image.remove() }
        let session = try #require(DiskSession())
        let drive = try #require(image.drive(in: session))
        let child = try Holding.start(in: URL(fileURLWithPath: image.mountPoint))
        do {
            try await session.eject(drive)
            Issue.record("eject should have been refused")
        } catch {
            let failure = explain(error, drive: drive)
            #expect(failure.failure.kind == .busy)
            #expect(failure.holders.contains { $0.pid == child.processIdentifier })
        }
        child.terminate()
        child.waitUntilExit()
        try await session.eject(drive)
    }

    @Test func sleepUnmountsAndWakeRemounts() async throws {
        let image = try TestImage(fs: "APFS")
        defer { image.remove() }
        let session = try #require(DiskSession())
        let others = session.drives().filter { $0.volumes.allSatisfy { $0.path != image.mountPoint } }
        let keep = others.reduce(into: Set<String>()) { $0.formUnion($1.uuids) }
        let sleeper = SleepCoordinator(session: session)
        let failures = await sleeper.prepareForSleep(keepMounted: keep, includeImages: true)
        #expect(failures.isEmpty)
        #expect(image.drive(in: session) == nil)
        #expect(await sleeper.restoreAfterWake().isEmpty)
        #expect(await image.settles(in: session, mounted: true))
    }
}

/// A 20 MB image attached out of Finder's sight, under a unique volume name.
struct TestImage {
    let file: URL
    let mountPoint: String

    init(fs: String) throws {
        let name = "UnplugTest-\(UUID().uuidString.prefix(Self.idLength))"
        file = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).dmg")
        mountPoint = "/Volumes/\(name)"
        try Self.hdiutil(["create", "-size", "20m", "-fs", fs, "-volname", name, "-quiet", file.path])
        try Self.hdiutil(["attach", "-nobrowse", "-quiet", file.path])
    }

    func drive(in session: DiskSession) -> Drive? {
        session.drives().first { $0.volumes.contains { $0.path == mountPoint } }
    }

    /// Waits for the mount table to catch up with DiskArbitration's callback.
    func settles(in session: DiskSession, mounted: Bool) async -> Bool {
        for _ in 0..<Self.polls {
            if (drive(in: session) != nil) == mounted {
                return true
            }
            try? await Task.sleep(for: Self.pollInterval)
        }
        return false
    }

    private static let idLength = 8
    private static let polls = 30
    private static let pollInterval: Duration = .milliseconds(pollMilliseconds)
    private static let pollMilliseconds = 100

    func remove() {
        try? Self.hdiutil(["detach", "-force", "-quiet", mountPoint])
        try? FileManager.default.removeItem(at: file)
    }

    private static func hdiutil(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw CocoaError(.fileWriteUnknown)
        }
    }
}

/// `disk5s1` → `disk5`.
func wholeDisk(of bsdName: String) -> String {
    let number = bsdName.dropFirst("disk".count)
    guard let slice = number.lastIndex(of: "s") else {
        return bsdName
    }
    return String(bsdName[..<slice])
}
