import Foundation
#if canImport(Sparkle)
import Sparkle
#endif

/// Sparkle's updater. Built without the framework (`swift test`, an offline build) it has no updater and says so.
@MainActor
final class Updater: ObservableObject {
    /// Whether "Check for Updates…" can run now: false without Sparkle and while a check is under way.
    @Published private(set) var canCheck = false

#if canImport(Sparkle)
    private let driverDelegate = GentleReminders()
    private var controller: SPUStandardUpdaterController?
    private var canCheckObservation: NSKeyValueObservation?
#endif

    init() {
#if canImport(Sparkle)
        let made = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: nil, userDriverDelegate: driverDelegate
        )
        controller = made
        canCheck = made.updater.canCheckForUpdates
        canCheckObservation = made.updater.observe(\.canCheckForUpdates, options: [.new]) { [weak self] updater, _ in
            let value = updater.canCheckForUpdates
            Task { @MainActor in self?.canCheck = value }
        }
#endif
    }

    /// The menu item. Sparkle owns the rest: notes, download, relaunch.
    func checkNow() {
#if canImport(Sparkle)
        controller?.updater.checkForUpdates()
#endif
    }
}

#if canImport(Sparkle)
// shortcut: no badge on the menu icon for a waiting update, add one if users miss updates.
/// A menu bar app has no window to come forward with; this keeps a scheduled update alert from stealing focus.
private final class GentleReminders: NSObject, SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }
}
#endif
