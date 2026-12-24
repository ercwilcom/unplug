import Foundation

/// A disk's own health check, as `diskutil info` words it.
public enum SmartState: Equatable, Sendable {
    case verified
    case failing
    case unknown

    static let verifiedValue = "Verified"
    static let failingValue = "Failing"

    init(diskutilValue: String?) {
        switch diskutilValue {
        case Self.verifiedValue:
            self = .verified
        case Self.failingValue:
            self = .failing
        default:
            self = .unknown
        }
    }

    /// One failing disk fails the set; one silent disk makes the set unknown.
    static func worst(of states: [SmartState]) -> SmartState {
        if states.contains(.failing) {
            return .failing
        }
        return states.allSatisfy { $0 == .verified } && !states.isEmpty ? .verified : .unknown
    }
}

/// One AppleRAID set, from `diskutil appleRAID list -plist`.
public struct RaidSet: Equatable, Sendable {
    public let level: String
    public let isOnline: Bool
    public let isRebuilding: Bool
    /// Whole-disk BSD names of the members that are present.
    public let memberDisks: [String]
    public let onlineMembers: Int
    public let listedMembers: Int
    /// BSD name of the set's own device; gone while the set is offline.
    public let device: String?

    static let onlineStatus = "Online"
    static let rebuildingPrefix = "Rebuilding"

    public func holds(_ drive: Drive) -> Bool {
        memberDisks.contains(drive.id) || device == drive.id
    }

    static func parse(_ plist: Data) -> [RaidSet] {
        let root = try? PropertyListSerialization.propertyList(from: plist, format: nil)
        let sets = (root as? [String: Any])?[Key.sets] as? [[String: Any]] ?? []
        return sets.map(RaidSet.init(entry:))
    }

    init(entry: [String: Any]) {
        let members = entry[Key.members] as? [[String: Any]] ?? []
        let statuses = members.map { $0[Key.memberStatus] as? String ?? "" }
        level = entry[Key.level] as? String ?? ""
        isOnline = entry[Key.status] as? String == Self.onlineStatus
        isRebuilding = statuses.contains { $0.hasPrefix(Self.rebuildingPrefix) }
        memberDisks = members.compactMap { ($0[Key.bsdName] as? String).flatMap(wholeDiskName) }
        onlineMembers = statuses.filter { $0 == Self.onlineStatus }.count
        listedMembers = members.count
        device = entry[Key.bsdName] as? String
    }

    enum Key {
        static let sets = "AppleRAIDSets"
        static let members = "Members"
        static let memberStatus = "MemberStatus"
        static let status = "Status"
        static let level = "Level"
        static let bsdName = "BSD Name"
    }
}

/// `disk6s1` → `disk6`.
func wholeDiskName(_ bsdName: String) -> String? {
    bsdName.firstMatch(of: #/^disk\d+/#).map { String($0.output) }
}

public struct DiskSpace: Equatable, Hashable, Sendable {
    public let free: Int64
    public let total: Int64

    public init(free: Int64, total: Int64) {
        self.free = free
        self.total = total
    }

    /// Volumes sharing an APFS container all report the container's numbers: count each once.
    static func combined(_ parts: [DiskSpace]) -> DiskSpace? {
        let distinct = Set(parts)
        guard !distinct.isEmpty else {
            return nil
        }
        return DiskSpace(free: distinct.map(\.free).reduce(0, +), total: distinct.map(\.total).reduce(0, +))
    }
}

/// What the menu says under a drive.
public struct DriveHealth: Equatable, Sendable {
    public let smart: SmartState
    public let raid: RaidSet?
    public let space: DiskSpace?

    public init(smart: SmartState, raid: RaidSet?, space: DiskSpace?) {
        self.smart = smart
        self.raid = raid
        self.space = space
    }

    public var needsAttention: Bool {
        smart == .failing || raid?.isOnline == false
    }
}
