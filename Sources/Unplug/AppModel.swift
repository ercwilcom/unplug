import AppKit
import ServiceManagement
import UnplugKit

/// What the menu shows and does. Disk work happens in UnplugKit; this keeps the menu in step with it.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var drives: [Drive] = []
    @Published private(set) var failures: [Drive.ID: EjectFailure] = [:]
    @Published private(set) var working: Set<Drive.ID> = []
    @Published private(set) var prefs = Prefs.load()
    @Published private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled

    private let session = DiskSession()
    private var sleeper: SleepCoordinator?
    private var power: PowerWatch?
    private var hotkey: Hotkey?

    init() {
        guard let session else {
            return
        }
        sleeper = SleepCoordinator(session: session)
        session.watch { [weak self] in
            Task { @MainActor in self?.refresh() }
        }
        power = makePowerWatch()
        hotkey = Hotkey { [weak self] in
            Task { @MainActor in await self?.ejectAll() }
        }
        refresh()
    }

    var iconName: String {
        if !failures.isEmpty {
            return "exclamationmark.triangle"
        }
        return prefs.unmountOnSleep ? "eject.fill" : "eject"
    }

    func refresh() {
        drives = session?.drives() ?? []
        let present = Set(drives.map(\.id))
        failures = failures.filter { present.contains($0.key) }
    }

    // MARK: Ejecting

    func ejectAll() async {
        await withTaskGroup(of: Void.self) { group in
            for drive in drives {
                group.addTask { await self.eject(drive) }
            }
        }
    }

    func eject(_ drive: Drive) async {
        guard let session, !working.contains(drive.id) else {
            return
        }
        working.insert(drive.id)
        failures[drive.id] = nil
        defer { working.remove(drive.id) }
        do {
            try await session.eject(drive)
        } catch {
            failures[drive.id] = explain(error, drive: drive)
        }
        refresh()
    }

    /// Asks the holding apps to quit (they may ask to save), then tries again.
    func quitHoldersAndEject(_ drive: Drive) async {
        let apps = (failures[drive.id]?.holders ?? []).compactMap { NSRunningApplication(processIdentifier: $0.pid) }
        apps.forEach { $0.terminate() }
        for _ in 0..<Self.quitPolls where apps.contains(where: { !$0.isTerminated }) {
            try? await Task.sleep(for: Self.quitPollInterval)
        }
        await eject(drive)
    }

    private static let quitPolls = 20
    private static let quitPollMilliseconds = 250
    private static let quitPollInterval: Duration = .milliseconds(quitPollMilliseconds)

    // MARK: Settings

    func setUnmountOnSleep(_ isOn: Bool) {
        prefs.unmountOnSleep = isOn
        prefs.save()
    }

    func toggleKeepMounted(_ drive: Drive) {
        prefs.toggleKeepMounted(drive)
        prefs.save()
    }

    func setOpensAtLogin(_ isOn: Bool) {
        do {
            if isOn {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("Unplug: login item change failed: %@", error.localizedDescription)
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: Sleep and wake

    private func makePowerWatch() -> PowerWatch? {
        PowerWatch(
            onSleep: { [weak self] allow in
                Task { @MainActor in
                    await self?.prepareForSleep()
                    allow()
                }
            },
            onWake: { [weak self] in
                Task { @MainActor in await self?.restoreAfterWake() }
            }
        )
    }

    private func prepareForSleep() async {
        guard prefs.unmountOnSleep, let sleeper else {
            return
        }
        let failed = await sleeper.prepareForSleep(keepMounted: prefs.keepMounted)
        for failure in failed {
            failures[failure.drive.id] = failure
        }
    }

    private func restoreAfterWake() async {
        guard let sleeper else {
            return
        }
        let failed = await sleeper.restoreAfterWake()
        if !failed.isEmpty {
            NSLog("Unplug: could not remount %@", failed.joined(separator: ", "))
        }
        refresh()
    }
}
