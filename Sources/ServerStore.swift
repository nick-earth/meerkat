import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class ServerStore: ObservableObject {
    enum StopState: Equatable { case stopping(Date), stubborn, forcing(Date), failed(String) }

    struct Stats {
        var cpu = 0.0 // 1 is one full processor core
        var memory: UInt64 = 0
        var history: [Double] = [] // one value a second, newest last
    }

    @Published private(set) var servers: [Server] = []
    /// Only kept up to date while the panel is open.
    @Published private(set) var stats: [ProcessKey: Stats] = [:]
    @Published private(set) var others: [Server] = []
    @Published private(set) var busy: Set<ProcessKey> = []
    @Published private(set) var stops: [ProcessKey: StopState] = [:]
    @Published private(set) var notice = ""

    // View state lives here because SwiftUI's @State needs full Xcode to compile.
    @Published var hovered: ProcessKey?
    @Published var hoveredOther: ProcessKey?
    @Published private(set) var openAtLogin = SMAppService.mainApp.status == .enabled
    @Published private(set) var loginProblem = false

    private let queue = DispatchQueue(label: "meerkat.scan", qos: .userInitiated)
    private var scanning = false
    private var cpu: [ProcessKey: Double] = [:]
    private var samples: [ProcessKey: [Double]] = [:]
    private var memory: [ProcessKey: UInt64] = [:]
    private var panelOpen = false
    var dismissPanel: () -> Void = {}
    private var ticks = 0
    private var scans = 0
    private var lastBusy: [ProcessKey: Date] = [:]
    private var freed: [Int: Date] = [:]
    private var timers: [Timer] = []
    private var activity: NSObjectProtocol?

    func start() {
        // Without this macOS slows the timers down while only the menu bar item is showing.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Watching dev servers")
        refresh()
        // macOS has no notification for a port opening, so look often: twice a second while the panel is open, once a
        // second while only the menu bar item shows (its pins can wait half a second; the processor is better spared).
        every(0.5) { store in
            store.scans += 1
            if store.panelOpen || store.scans % 2 == 0 { store.refresh() }
        }
        every(0.5) { $0.sampleActivity() }
    }

    private func every(_ seconds: TimeInterval, _ work: @escaping @MainActor (ServerStore) -> Void) {
        let timer = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { if let self { work(self) } }
        }
        timer.tolerance = seconds / 10
        RunLoop.main.add(timer, forMode: .common)
        timers.append(timer)
    }

    func refresh() {
        guard !scanning else { return }
        scanning = true
        queue.async {
            let found = Scanner.scan()
            DispatchQueue.main.async { self.apply(found.servers, found.others) }
        }
    }

    private func apply(_ found: [Server], _ newOthers: [Server]) {
        scanning = false
        let now = Date(), old = servers
        var new = found, states = stops
        // Closing its port isn't the same as quitting: a server can stop listening and hang on (waiting for open
        // connections, say). One that was asked to stop stays in the list until its processes have really gone.
        for (key, state) in stops where !found.contains(where: { $0.key == key }) {
            guard let server = old.first(where: { $0.key == key }) else { continue }
            let left = server.members.filter(Scanner.isRunning)
            if let heir = found.first(where: { !Set($0.members).isDisjoint(with: left) }) {
                // The main process went but a worker still holds the port, so the worker's row carries on the stop.
                states[key] = nil
                if states[heir.key] == nil { states[heir.key] = state }
            } else if !left.isEmpty {
                new.append(Server(key: key, members: left, ports: server.ports, name: server.name, tool: server.tool,
                                  folder: server.folder, path: server.path, app: server.app))
            }
        }
        new.sort { ($0.ports[0], $0.key.pid) < ($1.ports[0], $1.key.pid) }
        let live = Set(new.map(\.key)), known = Set(old.map(\.key))
        for (key, state) in states {
            if !live.contains(key) {
                states[key] = nil
                if let server = old.first(where: { $0.key == key }) {
                    notice = "Stopped \(server.project) on port \(server.ports[0])"
                    server.ports.forEach { freed[$0] = now }
                }
            } else if case .stopping(let since) = state, now.timeIntervalSince(since) > 5 {
                states[key] = .stubborn
            } else if case .forcing(let since) = state, now.timeIntervalSince(since) > 5 {
                states[key] = .failed("macOS couldn’t end this process.")
            }
        }
        for (port, when) in freed {
            if now.timeIntervalSince(when) > 15 { freed[port] = nil; continue }
            if new.contains(where: { $0.ports.contains(port) && !known.contains($0.key) }) {
                freed[port] = nil
                notice = "Port \(port) is in use again. Another program restarted the server."
            }
        }
        if new != old || states != stops {
            withAnimation(.snappy) { servers = new; stops = states }
        }
        if newOthers != others { others = newOthers }
    }

    /// A server counts as active for a moment after it works clearly harder than its own idle level.
    /// Some tools (Vite, for one) never go fully quiet, so a fixed limit would keep them blinking.
    private func sampleActivity() {
        let now = Date()
        var next: [ProcessKey: Double] = [:]
        for server in servers {
            let usage = server.members.map { Scanner.usage($0.pid) }
            let total = usage.reduce(0) { $0 + $1.cpu }
            memory[server.key] = usage.reduce(0) { $0 + $1.memory }
            next[server.key] = total
            guard let before = cpu[server.key] else { continue }
            let used = max(0, total - before)
            let recent = Array(((samples[server.key] ?? []) + [used]).suffix(120)) // the last minute
            samples[server.key] = recent
            let idle = recent.sorted()[recent.count / 5]
            if recent.count > 4, used > idle * 2 + 0.0012 { lastBusy[server.key] = now }
        }
        cpu = next
        samples = samples.filter { next[$0.key] != nil }
        memory = memory.filter { next[$0.key] != nil }
        lastBusy = lastBusy.filter { next[$0.key] != nil && now.timeIntervalSince($0.value) < 1.4 }
        let active = Set(lastBusy.keys)
        if active != busy { busy = active }
        ticks += 1
        if panelOpen, ticks % 2 == 0 { publishStats() }
    }

    private func publishStats() {
        stats = memory.reduce(into: [:]) { out, entry in
            let recent = samples[entry.key] ?? [] // two a second, so a pair adds up to one second of work
            let pairs = stride(from: recent.count - 2, through: 0, by: -2).prefix(Self.historyLength).map { recent[$0] + recent[$0 + 1] }
            out[entry.key] = Stats(cpu: pairs.prefix(2).reduce(0, +) / Double(max(1, min(2, pairs.count))), memory: entry.value, history: pairs.reversed())
        }
    }

    static let historyLength = 14

    /// Something that isn't a dev server, stopped from its right-click menu. An app is asked to quit the way the Dock
    /// asks it, so it can save and tidy up; anything else gets the same polite request as Stop.
    func stopOther(_ other: Server) {
        if let app = other.app, let running = NSWorkspace.shared.runningApplications.first(where: { $0.bundleURL?.path == app }) {
            running.terminate()
        } else {
            for member in other.members where Scanner.isRunning(member) { kill(member.pid, SIGTERM) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.refresh() }
    }

    func stop(_ server: Server) {
        let force = stops[server.key] == .stubborn
        stops[server.key] = force ? .forcing(Date()) : .stopping(Date())
        notice = ""
        for member in server.members where Scanner.isRunning(member) {
            if kill(member.pid, force ? SIGKILL : SIGTERM) != 0, errno != ESRCH {
                stops[server.key] = .failed("Couldn’t stop it: \(String(cString: strerror(errno))).")
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.refresh() }
    }

    /// Called as the menu panel opens.
    func panelOpened() {
        notice = ""
        hovered = nil
        hoveredOther = nil
        panelOpen = true
        publishStats()
        refreshLogin()
        refresh()
    }

    func panelClosed() {
        panelOpen = false
        loginProblem = false     // it's been seen
    }

    /// It can be changed in System Settings too, so it's read again whenever it's about to be shown.
    func refreshLogin() { openAtLogin = SMAppService.mainApp.status == .enabled }

    #if SNAPSHOT
    /// Made-up servers for Tools/snapshot, so its pictures never show what's running on the Mac that drew them.
    func show(_ servers: [Server], others: [Server], busy: Set<ProcessKey>, stats: [ProcessKey: Stats], hovered: ProcessKey?) {
        self.servers = servers; self.others = others; self.busy = busy; self.stats = stats; self.hovered = hovered
    }
    #endif

    func setOpenAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            refreshLogin()
            loginProblem = on != openAtLogin     // macOS can accept it and still wait for approval in System Settings
        } catch {
            refreshLogin()
            loginProblem = true
        }
    }
}

extension UInt64 {
    /// "84 MB" or "1.2 GB", counted the way Activity Monitor does.
    var asMemory: String {
        let mb = Double(self) / 1_048_576
        return mb < 1000 ? "\(Int(mb.rounded())) MB" : String(format: "%.1f GB", mb / 1024)
    }
}
