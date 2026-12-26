import SwiftUI
import UnplugKit

struct MenuContent: View {
    @ObservedObject var model: AppModel
    @ObservedObject var updater: Updater

    private static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String

    var body: some View {
        Button("menu.ejectAll") {
            Task { await model.ejectAll() }
        }
        .keyboardShortcut("e", modifiers: [.command, .option, .control])
        .disabled(model.drives.isEmpty)

        Divider()

        if model.drives.isEmpty {
            Text("menu.noDisks")
        }
        ForEach(model.drives) { drive in
            DriveRow(model: model, drive: drive)
        }

        Divider()

        Button("menu.diskActivity", action: DiskActivity.open)

        Divider()

        SleepSettings(model: model)

        Toggle("menu.openAtLogin", isOn: Binding(get: { model.opensAtLogin }, set: model.setOpensAtLogin))

        Button("menu.checkForUpdates") { updater.checkNow() }
            .disabled(!updater.canCheck)

        if let version = Self.version {
            Text("menu.version \(version)")
        }

        Divider()

        Button("menu.quit") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}

private struct DriveRow: View {
    @ObservedObject var model: AppModel
    let drive: Drive

    private var iconName: String {
        if model.health[drive.id]?.needsAttention == true {
            return "exclamationmark.triangle"
        }
        return drive.isDiskImage ? "opticaldiscdrive" : "externaldrive"
    }

    var body: some View {
        Button {
            Task { await model.eject(drive) }
        } label: {
            Label(drive.name, systemImage: iconName)
        }
        .disabled(model.working.contains(drive.id))

        if let health = model.health[drive.id] {
            ForEach(HealthText.lines(health), id: \.self) { Text($0) }
        }

        if let failure = model.failures[drive.id] {
            FailureLines(model: model, failure: failure)
        }
    }
}

private struct FailureLines: View {
    @ObservedObject var model: AppModel
    let failure: EjectFailure

    var body: some View {
        Text(FailureText.reason(failure))
        if !failure.holders.isEmpty {
            Button(FailureText.quitAction(failure.holders)) {
                Task { await model.quitHoldersAndEject(failure.drive) }
            }
        }
    }
}

private struct SleepSettings: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Toggle(
            "menu.unmountOnSleep",
            isOn: Binding(get: { model.prefs.unmountOnSleep }, set: model.setUnmountOnSleep)
        )
        let physical = model.drives.filter { !$0.isDiskImage }
        if model.prefs.unmountOnSleep, !physical.isEmpty {
            Menu("menu.keepMounted") {
                ForEach(physical) { drive in
                    Toggle(drive.name, isOn: Binding(
                        get: { model.prefs.keepsMounted(drive) },
                        set: { _ in model.toggleKeepMounted(drive) }
                    ))
                }
            }
        }
    }
}
