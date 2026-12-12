import SwiftUI
import UnplugKit

struct MenuContent: View {
    @ObservedObject var model: AppModel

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

        SleepSettings(model: model)

        Toggle("menu.openAtLogin", isOn: Binding(get: { model.opensAtLogin }, set: model.setOpensAtLogin))

        Divider()

        Button("menu.quit") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}

private struct DriveRow: View {
    @ObservedObject var model: AppModel
    let drive: Drive

    var body: some View {
        Button {
            Task { await model.eject(drive) }
        } label: {
            Label(drive.name, systemImage: drive.isDiskImage ? "opticaldiscdrive" : "externaldrive")
        }
        .disabled(model.working.contains(drive.id))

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

/// The wording for a failed eject, from the string catalogue.
enum FailureText {
    static func reason(_ failure: EjectFailure) -> String {
        if !failure.holders.isEmpty {
            return String(format: String(localized: "failure.heldBy %@"), names(failure.holders))
        }
        switch failure.failure.kind {
        case .busy:
            return String(localized: "failure.busyUnknown")
        case .timedOut:
            return String(localized: "failure.timedOut")
        case .notFound, .other:
            return String(localized: "failure.other")
        }
    }

    static func quitAction(_ holders: [Holder]) -> String {
        String(format: String(localized: "action.quitAndEject %@"), names(holders))
    }

    private static func names(_ holders: [Holder]) -> String {
        let unique = holders.map { appName($0) }.reduce(into: [String]()) { list, name in
            if !list.contains(name) {
                list.append(name)
            }
        }
        return ListFormatter.localizedString(byJoining: unique)
    }

    private static func appName(_ holder: Holder) -> String {
        NSRunningApplication(processIdentifier: holder.pid)?.localizedName ?? holder.name
    }
}
