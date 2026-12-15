import Foundation
import UnplugKit

// Developer tool and test harness: the same kit the menu bar app uses, from a terminal.

let usage = """
usage: unplugctl list
       unplugctl eject <disk|name|--all>
       unplugctl unmount <disk|name>
       unplugctl mount <bsdName>
       unplugctl holders <path>
"""

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func find(_ query: String, in drives: [Drive]) -> [Drive] {
    if query == "--all" {
        return drives
    }
    return drives.filter { $0.id == query || $0.volumes.contains { $0.name == query || $0.bsdName == query } }
}

func describe(_ error: Error) -> String {
    guard let failure = error as? DiskFailure else {
        return "\(error)"
    }
    return "\(failure.kind) \(String(format: "0x%08x", failure.status)) \(failure.message)"
}

func list(_ drives: [Drive]) {
    for drive in drives {
        let image = drive.isDiskImage ? " (image)" : ""
        print("\(drive.id)\(image): " + drive.volumes.map { "\($0.name) [\($0.bsdName) \($0.path)]" }.joined(separator: ", "))
    }
}

func act(_ verb: String, _ targets: [Drive], session: DiskSession) async {
    for drive in targets {
        do {
            try await (verb == "eject" ? session.eject(drive) : session.unmount(drive))
            print("\(verb)ed \(drive.name)")
        } catch {
            print("\(drive.name): \(describe(error))")
            let holders = Holders.find(onVolumes: drive.volumes.map(\.path))
            holders.forEach { print("  held by \($0.name) (\($0.pid))") }
        }
    }
}

func run(_ arguments: [String]) async {
    guard let session = DiskSession() else {
        fail("DiskArbitration is unavailable")
    }
    let verb = arguments.first ?? ""
    let operand = arguments.dropFirst().first ?? ""
    switch verb {
    case "list":
        list(session.drives())
    case "eject", "unmount":
        await act(verb, find(operand, in: session.drives()), session: session)
    case "mount":
        do {
            try await session.mount(bsdName: operand)
        } catch {
            fail(describe(error))
        }
    case "holders":
        Holders.find(onVolumes: [operand]).forEach { print("\($0.pid) \($0.name)") }
    default:
        fail(usage)
    }
}

await run(Array(CommandLine.arguments.dropFirst()))
