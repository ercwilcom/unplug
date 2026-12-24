import AppKit
import ServiceManagement
import UnplugKit

/// What the menu shows and does. Disk work happens in UnplugKit; this keeps the menu in step with it.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var drives: [Drive] = []
    @Published private(set) var failures: [Drive.ID: EjectFailure] = [:]
    @Published private(set) var working: Set<Drive.ID> = []
    @Published private(set) var health: [Drive.ID: DriveHealth] = [:]
    @Published private(set) var prefs = Prefs.load()
    @Published private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled

    private let session = DiskSession()
    private var sleeper: SleepCoordinator?
    private var power: PowerWatch?
    private var hotkey: Hotkey?
    private let notifier = Notifier()
    private var pendingSleepFailures: [EjectFailure] = []
    private var isProbing = false
    private var healthTriggers: [Any] = []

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
        watchHealth()
        refresh()
    }

    var iconName: String {
        if !failures.isEmpty || health.values.contains(where: \.needsAttention) {
            return "exclamationmark.triangle"
        }
        return prefs.unmountOnSleep ? "eject.fill" : "eject"
    }

    func refresh() {
        drives = session?.drives() ?? []
        let present = Set(drives.map(\.id))
        failures = failures.filter { present.contains($0.key) }
        refreshHealth()
    }

    // MARK: Health

    private static let healthPollInterval: TimeInterval = 1_800

    /// Fresh numbers when the menu opens; the slow poll keeps the menu bar icon honest in between.
    private func watchHealth() {
        let opened = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshHealth() }
        }
        let poll = Timer.scheduledTimer(withTimeInterval: Self.healthPollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshHealth() }
        }
        healthTriggers = [opened, poll]
    }

    func refreshHealth() {
        guard !isProbing else {
            return
        }
        isProbing = true
        let current = drives
        Task {
            health = await Task.detached { HealthProbe.health(of: current) }.value
            isProbing = false
        }
    }

    // MARK: Ejecting

    /// One banner for every drive that ejected, one per drive that did not.
    func ejectAll() async {
        let results = await withTaskGroup(of: (Drive, Bool).self) { group in
            for drive in drives {
                group.addTask { (drive, await self.performEject(drive)) }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
        notifier.ejected(results.filter(\.1).map(\.0))
    }

    func eject(_ drive: Drive) async {
        if await performEject(drive) {
            notifier.ejected([drive])
        }
    }

    /// Ejects and records any failure; true when the drive is gone.
    private func performEject(_ drive: Drive) async -> Bool {
        guard let session, !working.contains(drive.id) else {
            return false
        }
        working.insert(drive.id)
        failures[drive.id] = nil
        defer {
            working.remove(drive.id)
            refresh()
        }
        do {
            try await session.eject(drive)
            return true
        } catch {
            let failure = explain(error, drive: drive)
            failures[drive.id] = failure
            notifier.refused(failure, atSleep: false)
            return false
        }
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
        pendingSleepFailures = failed
        for failure in failed {
            failures[failure.drive.id] = failure
        }
    }

    private func restoreAfterWake() async {
        guard let sleeper else {
            return
        }
        // Posted on wake: a banner sent while the Mac falls asleep is never seen.
        pendingSleepFailures.forEach { notifier.refused($0, atSleep: true) }
        pendingSleepFailures = []
        let failed = await sleeper.restoreAfterWake()
        if !failed.isEmpty {
            NSLog("Unplug: could not remount %@", failed.joined(separator: ", "))
        }
        refresh()
    }
}
