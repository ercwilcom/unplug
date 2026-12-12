import Foundation
import Testing
@testable import UnplugKit

@Suite struct HoldersTests {
    @Test func pathMatchingStopsAtTheVolumeBoundary() {
        #expect(Holders.isInside("/Volumes/A", volume: "/Volumes/A"))
        #expect(Holders.isInside("/Volumes/A/file", volume: "/Volumes/A"))
        #expect(!Holders.isInside("/Volumes/AB/file", volume: "/Volumes/A"))
    }

    @Test func findsAProcessWorkingInsideAFolder() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let child = try Holding.start(in: folder)
        defer { child.terminate() }
        let holders = Holders.find(onVolumes: [try realPath(folder)])
        #expect(holders.contains { $0.pid == child.processIdentifier && $0.name == "sleep" })
    }
}

/// A `sleep` process whose working directory is the given folder.
enum Holding {
    private static let settleSeconds = 0.3

    static func start(in folder: URL) throws -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sleep")
        process.arguments = ["30"]
        process.currentDirectoryURL = folder
        try process.run()
        Thread.sleep(forTimeInterval: settleSeconds)
        return process
    }
}

/// The path the kernel reports, with /var resolved to /private/var.
func realPath(_ url: URL) throws -> String {
    guard let resolved = realpath(url.path, nil) else {
        throw CocoaError(.fileNoSuchFile)
    }
    defer { free(resolved) }
    return String(cString: resolved)
}
