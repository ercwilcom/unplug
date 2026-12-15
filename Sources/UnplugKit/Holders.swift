import Darwin
import Foundation

/// A process with a file open (or its working directory) on a volume being ejected.
public struct Holder: Equatable, Hashable, Sendable {
    public let pid: pid_t
    public let name: String
}

/// Names the processes holding a volume. Sees only this user's processes: root ones
/// such as Spotlight's `mds_stores` stay invisible without a privileged helper, by design.
public enum Holders {
    /// Processes with a file or working directory on any of the given volume paths.
    public static func find(onVolumes paths: [String]) -> [Holder] {
        let ownPID = getpid()
        return allPIDs()
            .filter { $0 != ownPID && holdsAny(pid: $0, paths: paths) }
            .map { Holder(pid: $0, name: processName($0)) }
    }

    static func isInside(_ path: String, volume: String) -> Bool {
        path == volume || path.hasPrefix(volume + "/")
    }

    private static func holdsAny(pid: pid_t, paths: [String]) -> Bool {
        let open = openPaths(pid: pid)
        return open.contains { file in paths.contains { isInside(file, volume: $0) } }
    }

    /// Room for processes or descriptors that appear between the sizing call and the real one.
    private static let headroomFactor = 2
    private static let headroomEntries = 8

    static func allPIDs() -> [pid_t] {
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else {
            return []
        }
        var pids = [pid_t](repeating: 0, count: Int(estimate) * headroomFactor)
        let count = pids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
        return Array(pids.prefix(Int(max(count, 0)))).filter { $0 > 0 }
    }

    /// The working directory and every open vnode of a process; empty when it is not ours to read.
    static func openPaths(pid: pid_t) -> [String] {
        var paths = fileDescriptors(pid: pid).compactMap { vnodePath(pid: pid, fd: $0) }
        if let cwd = workingDirectory(pid: pid) {
            paths.append(cwd)
        }
        return paths
    }

    private static func fileDescriptors(pid: pid_t) -> [Int32] {
        let stride = MemoryLayout<proc_fdinfo>.stride
        let bytes = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard bytes > 0 else {
            return []
        }
        var infos = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(bytes) / stride + headroomEntries)
        let used = infos.withUnsafeMutableBytes { proc_pidinfo(pid, PROC_PIDLISTFDS, 0, $0.baseAddress, Int32($0.count)) }
        return infos.prefix(Int(max(used, 0)) / stride)
            .filter { $0.proc_fdtype == UInt32(PROX_FDTYPE_VNODE) }
            .map(\.proc_fd)
    }

    private static func vnodePath(pid: pid_t, fd: Int32) -> String? {
        var info = vnode_fdinfowithpath()
        let size = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
        guard proc_pidfdinfo(pid, fd, PROC_PIDFDVNODEPATHINFO, &info, size) == size else {
            return nil
        }
        return string(fromCArray: info.pvip.vip_path)
    }

    private static func workingDirectory(pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else {
            return nil
        }
        return string(fromCArray: info.pvi_cdir.vip_path)
    }

    static func processName(_ pid: pid_t) -> String {
        var buffer = [UInt8](repeating: 0, count: Int(MAXPATHLEN))
        let length = proc_name(pid, &buffer, UInt32(buffer.count))
        let name = length > 0 ? String(bytes: buffer.prefix(Int(length)), encoding: .utf8) : nil
        return name ?? String(pid)
    }
}
