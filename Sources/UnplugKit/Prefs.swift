import Foundation

/// Every setting, as one value stored in one place.
public struct Prefs: Codable, Equatable, Sendable {
    static let defaultsKey = "prefs"

    public var unmountOnSleep = true
    /// Volume UUIDs of drives left mounted on sleep.
    public var keepMounted: Set<String> = []

    public init() {
        // Defaults are the property initialisers.
    }

    public static func load(from defaults: UserDefaults = .standard) -> Self {
        guard let data = defaults.data(forKey: defaultsKey),
              let prefs = try? JSONDecoder().decode(Self.self, from: data)
        else {
            return Self()
        }
        return prefs
    }

    public func save(to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else {
            return
        }
        defaults.set(data, forKey: Self.defaultsKey)
    }

    public func keepsMounted(_ drive: Drive) -> Bool {
        !drive.uuids.isDisjoint(with: keepMounted)
    }

    public mutating func toggleKeepMounted(_ drive: Drive) {
        if keepsMounted(drive) {
            keepMounted.subtract(drive.uuids)
        } else {
            keepMounted.formUnion(drive.uuids)
        }
    }
}
