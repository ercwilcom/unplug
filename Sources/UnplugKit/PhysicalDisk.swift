import DiskArbitration
import IOKit

/// Finds the physical device under a disk: an APFS volume lives on a synthesized
/// container disk, and only the physical store beneath it can be ejected.
enum PhysicalDisk {
    static let mediaClass = "IOMedia"
    static let wholeKey = "Whole"
    static let bsdNameKey = "BSD Name"

    /// BSD name of the outermost whole IOMedia above `disk`, or the disk's own whole disk.
    static func wholeBSDName(of disk: DADisk) -> String? {
        guard let whole = DADiskCopyWholeDisk(disk) else {
            return nil
        }
        let own = DADiskGetBSDName(whole).map { String(cString: $0) }
        let media = DADiskCopyIOMedia(whole)
        guard media != 0 else {
            return own
        }
        defer { IOObjectRelease(media) }
        return outermostWholeMedia(above: media) ?? own
    }

    private static func outermostWholeMedia(above start: io_object_t) -> String? {
        var found: String?
        var entry = start
        IOObjectRetain(entry)
        while let parent = parent(of: entry) {
            IOObjectRelease(entry)
            entry = parent
            if let name = wholeMediaName(entry) {
                found = name
            }
        }
        IOObjectRelease(entry)
        return found
    }

    private static func parent(of entry: io_object_t) -> io_object_t? {
        var parent: io_object_t = 0
        let result = IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent)
        return result == KERN_SUCCESS && parent != 0 ? parent : nil
    }

    private static func wholeMediaName(_ entry: io_object_t) -> String? {
        guard IOObjectConformsTo(entry, mediaClass) != 0,
              property(entry, wholeKey) as? Bool == true
        else {
            return nil
        }
        return property(entry, bsdNameKey) as? String
    }

    private static func property(_ entry: io_object_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}
