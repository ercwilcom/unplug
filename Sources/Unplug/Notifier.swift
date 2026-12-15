import UnplugKit
import UserNotifications

/// Banners for what happened to a disk while the menu was closed: ejected, refused, or refused at sleep.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()

    override init() {
        super.init()
        center.delegate = self
        center.requestAuthorization(options: [.alert]) { granted, error in
            if let error {
                NSLog("Unplug: notifications unavailable: %@", error.localizedDescription)
            } else {
                NSLog("Unplug: notifications %@", granted ? "allowed" : "turned off by the user")
            }
        }
    }

    func ejected(_ drives: [Drive]) {
        guard !drives.isEmpty else {
            return
        }
        let names = ListFormatter.localizedString(byJoining: drives.map(\.name))
        post(title: String(localized: "notify.safeToUnplug"), body: names)
    }

    func refused(_ failure: EjectFailure, atSleep: Bool) {
        let key: String.LocalizationValue = atSleep ? "notify.notEjectedAtSleep %@" : "notify.notEjected %@"
        let title = String(format: String(localized: key), failure.drive.name)
        post(title: title, body: FailureText.reason(failure))
    }

    private func post(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    /// Show the banner even while the menu is open and Unplug counts as the active app.
    func userNotificationCenter(
        _: UNUserNotificationCenter,
        willPresent _: UNNotification,
        // The protocol requirement declares the handler @escaping; dropping it breaks conformance.
        // swiftlint:disable:next unneeded_escaping
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list])
    }
}
