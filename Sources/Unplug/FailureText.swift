import AppKit
import UnplugKit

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
