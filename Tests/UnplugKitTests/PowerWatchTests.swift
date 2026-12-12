import Foundation
import Testing
@testable import UnplugKit

/// Routing only: a real sleep is checked by hand on Claudia, never on the laptop.
@Suite struct PowerWatchTests {
    @Test func willSleepAsksAndPoweredOnWakes() throws {
        let events = Events()
        let watch = try #require(PowerWatch(
            onSleep: { allow in
                events.add("sleep")
                allow()
            },
            onWake: { events.add("wake") }
        ))
        watch.handle(PowerWatch.systemWillSleep, notificationID: 0)
        watch.handle(PowerWatch.systemHasPoweredOn, notificationID: 0)
        watch.handle(PowerWatch.canSystemSleep, notificationID: 0)
        #expect(events.list == ["sleep", "wake"])
    }
}

final class Events: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String] = []

    var list: [String] {
        lock.withLock { items }
    }

    func add(_ item: String) {
        lock.withLock { items.append(item) }
    }
}
