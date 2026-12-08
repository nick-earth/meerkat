import AppKit
import Combine
import SwiftUI

/// Meerkat lives only in the menu bar: no window and no Dock icon.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = ServerStore()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var panel: StatusPanel?
    private var watchers: Set<AnyCancellable> = []
    private var count = 0
    /// Each meerkat's place in its rise (0 crouched out of sight, 1 standing) and whether it's on the way up.
    private var levels = [1] + [CGFloat](repeating: 0, count: Art.most - 1), rising = [Bool](repeating: true, count: Art.most)
    /// How far the first meerkat has sunk towards just peeking out (1), which it does while nothing is running.
    private var sink: CGFloat = 1
    /// Which meerkats belong to a busy server, and so hop now and then.
    private var busy = [Bool](repeating: false, count: Art.most)
    private var mover: Timer?
    private var last = CACurrentMediaTime()
    private var barWatcher: NSKeyValueObservation?

    func applicationDidFinishLaunching(_ notification: Notification) {
        item.button?.imagePosition = .imageLeading

        panel = item.button.map { StatusPanel(store: store, button: $0) }

        store.$servers.sink { [weak self] servers in
            guard let self else { return }
            count = servers.count
            // One meerkat per server, up to five; a number joins them beyond that.
            item.button?.title = count > Art.most ? " \(count)" : ""
            let summary = "\(count) dev server\(count == 1 ? "" : "s") running"
            item.button?.toolTip = summary
            item.button?.setAccessibilityLabel("Meerkat, \(summary)")
            move()
        }.store(in: &watchers)
        // The nth server's meerkat is the nth one along; it hops while that server is working.
        store.$busy.combineLatest(store.$servers).sink { [weak self] busy, servers in
            guard let self else { return }
            let now = (0..<Art.most).map { $0 < servers.count && busy.contains(servers[$0].key) }
            if now != self.busy { self.busy = now; self.move() }
        }.store(in: &watchers)
        // The menu bar turns light or dark with the wallpaper, whatever the system appearance is.
        barWatcher = item.button?.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { self?.draw() }
        }
        store.start()
        Updater.shared.start()

        let launch = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = launch?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
        if !atLogin { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.panel?.open() } }
    }

    // Opening the app again from Spotlight or Finder shows the panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        panel?.open()
        return false
    }

    // MARK: Menu bar meerkats

    /// A meerkat pops up for each server that starts (straight up, a touch past standing, a quick bounce), and when one
    /// stops it gives a startled hop and dives out of sight. While its server is busy it chirps up in little hops. With
    /// nobody running, the first sinks until only its head peeks over. The timer runs only while something moves, at
    /// 30 frames a second, and stops as soon as everything is still.
    private func move() {
        let out = min(count, Art.most)
        for i in 0..<Art.most { rising[i] = i < max(out, 1) }        // the first stays out, peeking, with none
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            for i in 0..<Art.most { levels[i] = i < max(out, 1) ? 1 : 0 }
            sink = out == 0 ? 1 : 0
            return draw()
        }
        guard mover == nil else { return }
        last = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { return timer.invalidate() }
                if !self.step() { timer.invalidate(); self.mover = nil }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        mover = timer
    }

    /// One frame. Returns whether anything is still moving.
    private func step() -> Bool {
        let now = CACurrentMediaTime(), dt = CGFloat(min(0.1, now - last)); last = now
        var moving = false
        for i in 0..<Art.most {
            let goal: CGFloat = rising[i] ? 1 : 0
            guard levels[i] != goal else { continue }
            moving = true
            levels[i] = rising[i] ? min(1, levels[i] + dt / CGFloat(Art.enterLength)) : max(0, levels[i] - dt / CGFloat(Art.exitLength))
        }
        // With nothing running the first sinks until only its head shows, and rises straight back for the next server.
        let goal: CGFloat = count == 0 ? 1 : 0
        if sink != goal {
            moving = true
            sink = goal > sink ? min(1, sink + dt / CGFloat(Art.peekLength)) : max(0, sink - dt / CGFloat(Art.peekLength))
        }
        // A hop already in the air finishes even if its server has just gone quiet.
        hopping = (0..<Art.most).map { i in rising[i] && levels[i] == 1 && (busy[i] || (hopping[i] && Art.inAir(i, at: now))) }
        draw()
        return moving || hopping.contains(true)
    }
    private var hopping = [Bool](repeating: false, count: Art.most)
    private var drawn: [Art.Pose] = []
    private var drawnDark = false

    private func draw() {
        let dark = item.button?.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark]).map { $0 == .darkAqua || $0 == .vibrantDark } ?? true
        let now = CACurrentMediaTime()
        var poses = (0..<Art.most).map { i -> Art.Pose in
            if !rising[i] { return levels[i] > 0 ? Art.exit(1 - levels[i]) : Art.Pose() }
            return hopping[i] ? Art.hop(i, at: now) : Art.enter(levels[i])
        }
        poses[0].peek = Art.ease(sink)
        guard poses != drawn || dark != drawnDark else { return }   // resting between hops: nothing to redraw
        drawn = poses; drawnDark = dark
        item.button?.image = Art.menuBarImage(poses: poses, dark: dark)
    }
}

// `Meerkat --list` prints what the app would show, then exits.
if CommandLine.arguments.contains("--list") {
    let found = Scanner.scan()
    for (label, list) in [("server", found.servers), ("other", found.others)] {
        for s in list { print(label, s.ports.map(String.init).joined(separator: ","), s.key.pid, s.process, s.folder, "members=\(s.members.count)", separator: "\t") }
    }
    exit(0)
}

MainActor.assumeIsolated {
    let delegate = AppDelegate()
    NSApplication.shared.delegate = delegate
    withExtendedLifetime(delegate) { NSApplication.shared.run() }
}
