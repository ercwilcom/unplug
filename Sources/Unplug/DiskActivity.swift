import AppKit

/// Opens Activity Monitor on its Disk tab.
enum DiskActivity {
    static let bundleID = "com.apple.ActivityMonitor"
    static let tabKey = "SelectedTab"
    static let diskTab = 3

    static func open() {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return
        }
        // Activity Monitor takes no tab request; it reads this at launch, so a running copy keeps its tab.
        if NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty {
            CFPreferencesSetAppValue(tabKey as CFString, diskTab as CFNumber, bundleID as CFString)
            CFPreferencesAppSynchronize(bundleID as CFString)
        }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }
}
