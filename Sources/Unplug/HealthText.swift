import Foundation
import UnplugKit

/// The wording under a drive, from the string catalogue.
enum HealthText {
    static let separator = " · "

    /// A healthy drive is one line; a problem gets its own line above the space.
    static func lines(_ health: DriveHealth) -> [String] {
        let space = health.space.map(spaceText)
        if let problem = problem(health) {
            return [problem] + [space].compactMap(\.self)
        }
        return [([status(health)] + [space].compactMap(\.self)).joined(separator: separator)]
    }

    static func problem(_ health: DriveHealth) -> String? {
        if health.smart == .failing {
            return String(localized: "health.failing")
        }
        guard let raid = health.raid else {
            return nil
        }
        if raid.isRebuilding {
            return String(format: String(localized: "health.rebuilding %@"), raid.level)
        }
        return raid.isOnline ? nil : degraded(raid)
    }

    private static func degraded(_ raid: RaidSet) -> String {
        let headline = String(format: String(localized: "health.degraded %@"), raid.level)
        guard raid.onlineMembers < raid.listedMembers else {
            return headline
        }
        let format = String(localized: "health.members %lld %lld")
        return headline + separator + String(format: format, raid.onlineMembers, raid.listedMembers)
    }

    private static func status(_ health: DriveHealth) -> String {
        if health.smart == .verified {
            return String(localized: "health.healthy")
        }
        return String(localized: health.raid == nil ? "health.unknown" : "health.arrayOnline")
    }

    private static func spaceText(_ space: DiskSpace) -> String {
        let free = ByteCountFormatter.string(fromByteCount: space.free, countStyle: .file)
        let total = ByteCountFormatter.string(fromByteCount: space.total, countStyle: .file)
        return String(format: String(localized: "health.space %@ %@"), free, total)
    }
}
