import Foundation
import IOKit
import IOKit.pwr_mgt

/// Sleep and wake notifications from IOKit. On will-sleep the Mac waits until `allow` is
/// called (or about 30 seconds pass), which is the window the disks are unmounted in.
public final class PowerWatch: @unchecked Sendable {
    public typealias SleepHandler = @Sendable (_ allow: @escaping @Sendable () -> Void) -> Void

    // iokit_common_msg() values; the C macros do not import into Swift.
    static let canSystemSleep: UInt32 = 0xE000_0270
    static let systemWillSleep: UInt32 = 0xE000_0280
    static let systemHasPoweredOn: UInt32 = 0xE000_0300

    private let onSleep: SleepHandler
    private let onWake: @Sendable () -> Void
    private let queue = DispatchQueue(label: "unplug.power")
    private var rootPort: io_connect_t = 0
    private var notifyPort: IONotificationPortRef?
    private var notifier: io_object_t = 0

    @preconcurrency
    public init?(onSleep: @escaping SleepHandler, onWake: @escaping @Sendable () -> Void) {
        self.onSleep = onSleep
        self.onWake = onWake
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        rootPort = IORegisterForSystemPower(refcon, &notifyPort, powerCallback, &notifier)
        guard rootPort != 0, let notifyPort else {
            return nil
        }
        IONotificationPortSetDispatchQueue(notifyPort, queue)
    }

    deinit {
        IODeregisterForSystemPower(&notifier)
        IOServiceClose(rootPort)
        if let notifyPort {
            IONotificationPortDestroy(notifyPort)
        }
    }

    func handle(_ message: UInt32, notificationID: Int) {
        switch message {
        case Self.canSystemSleep:
            IOAllowPowerChange(rootPort, notificationID)
        case Self.systemWillSleep:
            let port = rootPort
            onSleep { IOAllowPowerChange(port, notificationID) }
        case Self.systemHasPoweredOn:
            onWake()
        default:
            break
        }
    }
}

private let powerCallback: IOServiceInterestCallback = { refcon, _, message, argument in
    guard let refcon else {
        return
    }
    let watch = Unmanaged<PowerWatch>.fromOpaque(refcon).takeUnretainedValue()
    watch.handle(message, notificationID: Int(bitPattern: argument))
}
