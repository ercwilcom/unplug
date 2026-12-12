import DiskArbitration
import Foundation

/// One mounted volume a person would call "a disk on my desktop".
public struct Volume: Equatable, Hashable, Sendable {
    public let bsdName: String
    public let name: String
    public let path: String
    public let uuid: String?
    public let isDiskImage: Bool

    public init(bsdName: String, name: String, path: String, uuid: String?, isDiskImage: Bool) {
        self.bsdName = bsdName
        self.name = name
        self.path = path
        self.uuid = uuid
        self.isDiskImage = isDiskImage
    }
}

/// A physical device (or attached image) and the volumes on it. Ejecting acts on the whole drive.
public struct Drive: Identifiable, Equatable, Sendable {
    /// BSD name of the physical whole disk, e.g. `disk4`.
    public let id: String
    public let volumes: [Volume]

    public init(id: String, volumes: [Volume]) {
        self.id = id
        self.volumes = volumes
    }

    public var name: String {
        volumes.map(\.name).joined(separator: ", ")
    }

    public var isDiskImage: Bool {
        volumes.allSatisfy(\.isDiskImage)
    }

    /// Volume UUIDs, the stable identity a "keep mounted" exclusion is stored under.
    public var uuids: Set<String> {
        Set(volumes.compactMap(\.uuid))
    }
}

/// Decides from a DiskArbitration description whether a volume belongs in the menu.
public enum VolumeClassifier {
    static let volumesRoot = "/Volumes/"
    static let diskImageProtocol = "Virtual Interface"

    /// The volume to show for a DiskArbitration description, or nil when it is not an external disk.
    public static func volume(from description: [String: Any]) -> Volume? {
        guard let path = (description[Key.path] as? URL)?.path,
              isShown(path: path, description: description),
              let bsdName = description[Key.bsdName] as? String
        else {
            return nil
        }
        let name = description[Key.name] as? String ?? (path as NSString).lastPathComponent
        return Volume(
            bsdName: bsdName,
            name: name,
            path: path,
            uuid: uuidString(description[Key.uuid]),
            isDiskImage: description[Key.deviceProtocol] as? String == diskImageProtocol
        )
    }

    /// Under /Volumes, local, and not the Mac's own drive.
    static func isShown(path: String, description: [String: Any]) -> Bool {
        let isNetwork = description[Key.network] as? Bool ?? false
        let isInternal = description[Key.deviceInternal] as? Bool ?? false
        return path.hasPrefix(volumesRoot) && !isNetwork && !isInternal
    }

    static func uuidString(_ value: Any?) -> String? {
        guard let value else {
            return nil
        }
        if let string = value as? String {
            return string
        }
        guard CFGetTypeID(value as CFTypeRef) == CFUUIDGetTypeID() else {
            return nil
        }
        // The type ID check above makes this cast safe.
        // swiftlint:disable:next force_cast
        return CFUUIDCreateString(nil, (value as! CFUUID)) as String
    }

    enum Key {
        static let path = kDADiskDescriptionVolumePathKey as String
        static let bsdName = kDADiskDescriptionMediaBSDNameKey as String
        static let name = kDADiskDescriptionVolumeNameKey as String
        static let uuid = kDADiskDescriptionVolumeUUIDKey as String
        static let network = kDADiskDescriptionVolumeNetworkKey as String
        static let deviceInternal = kDADiskDescriptionDeviceInternalKey as String
        static let deviceProtocol = kDADiskDescriptionDeviceProtocolKey as String
    }
}

/// Groups volumes by the physical disk they live on, in a stable order.
public func groupDrives(_ pairs: [(physical: String, volume: Volume)]) -> [Drive] {
    var byPhysical: [String: [Volume]] = [:]
    for pair in pairs {
        byPhysical[pair.physical, default: []].append(pair.volume)
    }
    return byPhysical
        .map { Drive(id: $0.key, volumes: $0.value.sorted { $0.name < $1.name }) }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
}
