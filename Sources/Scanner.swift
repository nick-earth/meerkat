import Darwin
import Foundation

/// One exact process. The start time guards against macOS reusing a process number.
struct ProcessKey: Hashable {
    let pid: pid_t
    let startSeconds: UInt64
    let startMicroseconds: UInt64
}

struct ListeningProcess {
    let key: ProcessKey
    let parent: pid_t
    let ports: [Int]
    let path: String
    let folder: String
    let arguments: [String]
    let tool: String
    var name: String { (path as NSString).lastPathComponent }
}

struct Server: Identifiable, Equatable {
    let key: ProcessKey
    /// The process itself plus any workers holding the same port.
    let members: [ProcessKey]
    let ports: [Int]
    let name: String
    let tool: String
    let folder: String
    let path: String

    var id: ProcessKey { key }
    /// The app it belongs to, worked out once when the scan finds it (views ask for it on every redraw).
    let app: String?

    /// The app a process belongs to, for showing its icon: /Applications/Figma.app for its helper deep inside. Only
    /// bundles with an icon of their own count, so a bare tool packaged as an app doesn't show a blank one.
    static func app(for path: String) -> String? {
        guard let end = path.range(of: ".app/") else { return nil }
        let app = String(path[..<end.lowerBound]) + ".app"
        let info = Bundle(path: app)?.infoDictionary
        return info?["CFBundleIconFile"] != nil || info?["CFBundleIconName"] != nil ? app : nil
    }
    /// Part of macOS itself, which starts these again by itself, so Meerkat never offers to stop them.
    /// /usr/local isn't: that's where Homebrew puts things on Intel Macs.
    var isSystem: Bool {
        !path.hasPrefix("/usr/local/") && ["/usr/", "/System/", "/Library/Apple/"].contains { path.hasPrefix($0) }
    }
    /// What to call it: the app's name, or the program's.
    var label: String { app.map { (($0 as NSString).lastPathComponent as NSString).deletingPathExtension } ?? name }
    var started: Date { Date(timeIntervalSince1970: TimeInterval(key.startSeconds)) }
    var project: String { (folder as NSString).lastPathComponent }
    var shortFolder: String { (folder as NSString).abbreviatingWithTildeInPath }
    /// The project name is the last part of the path, so rows show only where it sits.
    var parentFolder: String { (shortFolder as NSString).deletingLastPathComponent }
    var process: String { tool.isEmpty || tool == name ? name : "\(name) · \(tool)" }
    /// "42s", "8m", "2h 14m" or "3d 4h".
    var uptime: String {
        let s = max(0, Int(Date().timeIntervalSince(started)))
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m" }
        if s < 86400 { return "\(s / 3600)h \(s % 3600 / 60)m" }
        return "\(s / 86400)d \(s % 86400 / 3600)h"
    }
    var url: URL { URL(string: "http://localhost:\(ports[0])")! }
}

/// Reads the process table directly through libproc, without running other programs.
enum Scanner {
    static func scan() -> (servers: [Server], others: [Server]) {
        let all = listening()
        return (group(all.filter(isDevServer)), group(all.filter { !isDevServer($0) }))
    }

    /// A running process's program and command line never change, so they're read once and kept until it ends.
    /// Reading and parsing them on every scan was most of Meerkat's own processor use. Only touched from one scan at a
    /// time (the store's serial queue, or `--list`).
    private struct Known { let path: String; let arguments: [String]; let tool: String }
    nonisolated(unsafe) private static var known: [ProcessKey: Known] = [:]
    nonisolated(unsafe) private static var pids = [pid_t](repeating: 0, count: 16384)

    static func listening() -> [ListeningProcess] {
        let bytes = proc_listpids(UInt32(PROC_UID_ONLY), getuid(), &pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        var seen: [ProcessKey: Known] = [:]
        let found: [ListeningProcess] = pids.prefix(max(0, Int(bytes)) / MemoryLayout<pid_t>.stride).compactMap { pid in
            guard pid > 1, pid != getpid() else { return nil }
            let ports = listeningPorts(pid)
            guard !ports.isEmpty, let info = bsdInfo(pid) else { return nil }
            let key = key(pid, info)
            let about = known[key] ?? {
                let arguments = arguments(pid)
                return Known(path: path(pid), arguments: arguments, tool: tool(arguments))
            }()
            seen[key] = about
            // The working folder can change (a shell's cd), and it's one cheap call, so it's always read fresh.
            return ListeningProcess(key: key, parent: pid_t(info.pbi_ppid), ports: ports,
                                    path: about.path, folder: folder(pid), arguments: about.arguments, tool: about.tool)
        }
        known = seen       // forget processes that have ended or stopped listening
        return found
    }

    static func isRunning(_ key: ProcessKey) -> Bool {
        guard let info = bsdInfo(key.pid), info.pbi_status != UInt32(SZOMB) else { return false }
        return self.key(key.pid, info) == key
    }

    /// Processor time used so far, in seconds, and memory as Activity Monitor counts it, in bytes.
    static func usage(_ pid: pid_t) -> (cpu: Double, memory: UInt64) {
        var usage = rusage_info_v2()
        let result = withUnsafeMutablePointer(to: &usage) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) }
        }
        guard result == 0 else { return (0, 0) }
        return (Double(usage.ri_user_time + usage.ri_system_time) * secondsPerTick, usage.ri_phys_footprint)
    }

    private static let secondsPerTick: Double = {
        var base = mach_timebase_info_data_t()
        mach_timebase_info(&base)
        return Double(base.numer) / Double(base.denom) / 1e9
    }()

    // MARK: Deciding what is a dev server

    private static let notServers: Set<String> = ["claude", "codex", "ssh", "sshd", "adb", "gopls", "copilot"]

    static func isDevServer(_ p: ListeningProcess) -> Bool {
        let path = p.path.replacingOccurrences(of: "/Python.app/Contents/", with: "/")
        if path.contains(".app/Contents/") && !path.contains(".framework/") { return false }
        if path.hasPrefix("/usr/libexec/") || path.contains("/claude/versions/") { return false }
        if path.hasPrefix("/System/Library/") && !path.hasPrefix("/System/Library/Frameworks/") { return false }
        let launchedAs = ((p.arguments.first ?? "") as NSString).lastPathComponent
        if notServers.contains(p.name.lowercased()) || notServers.contains(launchedAs.lowercased()) { return false }
        if p.folder.isEmpty || p.folder == "/" { return false }
        let outside = ["/System", "/Library", "/usr", "/opt", "/private/var/db", NSHomeDirectory() + "/Library"]
        return !outside.contains { p.folder == $0 || p.folder.hasPrefix($0 + "/") }
    }

    /// Reloaders and worker pools hold one port in several processes: show the topmost one.
    static func group(_ processes: [ListeningProcess]) -> [Server] {
        let byPid = Dictionary(processes.map { ($0.key.pid, $0) }, uniquingKeysWith: { a, _ in a })
        func top(_ p: ListeningProcess) -> ListeningProcess {
            guard let up = byPid[p.parent], up.key != p.key, !Set(up.ports).isDisjoint(with: p.ports) else { return p }
            return top(up)
        }
        return Dictionary(grouping: processes) { top($0).key }.map { key, members in
            let p = byPid[key.pid]!
            return Server(key: key, members: members.map(\.key).sorted { $0.pid < $1.pid },
                          ports: Set(members.flatMap(\.ports)).sorted(), name: p.name, tool: p.tool, folder: p.folder,
                          path: p.path, app: Server.app(for: p.path))
        }.sorted { ($0.ports[0], $0.key.pid) < ($1.ports[0], $1.key.pid) }
    }

    private static let scripts: Set<String> = ["js", "mjs", "cjs", "jsx", "ts", "mts", "cts", "tsx", "py", "rb", "php", "pl", "sh", "jar"]

    /// "vite" for node …/node_modules/.bin/vite, "http.server" for python -m http.server. This is shown in the panel, so
    /// it must never be an option's value (`--token abc`): after an option, only something named like a script counts.
    static func tool(_ arguments: [String]) -> String {
        let rest = Array(arguments.dropFirst())
        for argument in rest {
            let parts = argument.components(separatedBy: "/")
            if let i = parts.lastIndex(of: "node_modules"), i + 1 < parts.count {
                let next = parts[i + 1]
                if next == ".bin", i + 2 < parts.count { return parts[i + 2] }
                return next.hasPrefix("@") && i + 2 < parts.count ? "\(next)/\(parts[i + 2])" : next
            }
        }
        let python = ((arguments.first ?? "") as NSString).lastPathComponent.lowercased().hasPrefix("python")
        var afterOption = false     // the last argument was an option that may take this one as its value
        for (i, argument) in rest.enumerated() where !argument.isEmpty {
            if python, argument == "-m" { return i + 1 < rest.count ? rest[i + 1] : "" }
            if argument == "-c" || argument == "-e" { return "" }     // inline code
            if argument.hasPrefix("-") { afterOption = afterOption || !argument.contains("="); continue }
            let name = (argument as NSString).lastPathComponent
            if !afterOption || scripts.contains((name as NSString).pathExtension.lowercased()) { return name }
        }
        return ""
    }

    // MARK: libproc

    private static func key(_ pid: pid_t, _ info: proc_bsdinfo) -> ProcessKey {
        ProcessKey(pid: pid, startSeconds: info.pbi_start_tvsec, startMicroseconds: info.pbi_start_tvusec)
    }

    private static func bsdInfo(_ pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size ? info : nil
    }

    private static func listeningPorts(_ pid: pid_t) -> [Int] {
        let needed = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard needed > 0 else { return [] }
        let stride = MemoryLayout<proc_fdinfo>.stride
        var files = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(needed) / stride + 16)
        let used = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &files, Int32(files.count * stride))
        var ports = Set<Int>()
        for file in files.prefix(max(0, Int(used)) / stride) where file.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
            var info = socket_fdinfo()
            let size = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(pid, file.proc_fd, PROC_PIDFDSOCKETINFO, &info, size) == size,
                  Int(info.psi.soi_kind) == Int(SOCKINFO_TCP) else { continue }
            let tcp = info.psi.soi_proto.pri_tcp
            guard Int(tcp.tcpsi_state) == Int(TSI_S_LISTEN) else { continue }
            let port = UInt16(bigEndian: UInt16(truncatingIfNeeded: tcp.tcpsi_ini.insi_lport))
            if port > 0 { ports.insert(Int(port)) }
        }
        return ports.sorted()
    }

    private static func path(_ pid: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: 4096)
        return proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 ? String(cString: buffer) : ""
    }

    private static func folder(_ pid: pid_t) -> String {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return "" }
        return withUnsafeBytes(of: &info.pvi_cdir.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    private static func arguments(_ pid: pid_t) -> [String] {
        var mib = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return [] }
        var data = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &data, &size, nil, 0) == 0, size > 4 else { return [] }
        let count = data.withUnsafeBytes { Int($0.loadUnaligned(as: Int32.self)) }
        var i = 4
        while i < size, data[i] != 0 { i += 1 } // the executable's path
        while i < size, data[i] == 0 { i += 1 } // padding
        var out: [String] = []
        while i < size, out.count < count {
            let end = data[i..<size].firstIndex(of: 0) ?? size
            out.append(String(decoding: data[i..<end], as: UTF8.self))
            i = end + 1
        }
        return out
    }
}
