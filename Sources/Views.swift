import SwiftUI

/// A server's status, the way System Settings shows a connection: one small dot in the system green. While the server
/// is working a soft ring settles round it, and while it's stopping the dot turns yellow. Nothing blinks.
struct StatusDot: View {
    let busy: Bool
    var waiting = false

    var body: some View {
        let color = Color(nsColor: waiting ? .systemYellow : .systemGreen)
        Circle().fill(color).frame(width: 8, height: 8)
            .background(Circle().fill(color.opacity(busy && !waiting ? 0.3 : 0)).frame(width: 16, height: 16))
            .animation(.easeInOut(duration: 0.35), value: busy)
            .frame(width: 28, height: 28)
            .accessibilityElement()
            .accessibilityLabel(waiting ? "Stopping" : busy ? "Working" : "Running")
    }
}

/// One quiet line. A message joins it only when something happened, such as a server stopping.
struct Header: View {
    @ObservedObject var store: ServerStore

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(store.servers.isEmpty ? "No Servers Running" : "Servers").fontWeight(.semibold).fixedSize()
            Text(store.notice).font(.caption).lineLimit(2)
            Spacer(minLength: 0)
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
}

struct ServerRow: View {
    @ObservedObject var store: ServerStore
    let server: Server
    @Environment(\.openURL) private var openURL

    private var state: ServerStore.StopState? { store.stops[server.key] }
    private var waiting: Bool {
        switch state { case .stopping, .forcing: true; default: false }
    }
    private var problem: String? {
        switch state {
        case .stubborn: "Still running. Force Stop skips its cleanup."
        case .failed(let why): why
        default: nil
        }
    }
    private var hovered: Bool { store.hovered == server.key }

    /// Like a menu, the panel goes away once you pick something.
    private func open(_ url: URL) {
        openURL(url)
        store.dismissPanel()
    }

    private var stats: ServerStore.Stats { store.stats[server.key] ?? .init() }
    private var cpu: String { "\(Int((stats.cpu * 100).rounded()))%" }
    /// What it is, how long it's run and what it uses.
    private var details: String {
        if waiting { return "Stopping…" }
        var parts = [server.process, server.uptime]
        if stats.memory > 0 { parts.append(stats.memory.asMemory) }
        // Only real work joins the line, so it doesn't run out of room for a server ticking over at 1 or 2%.
        if stats.cpu >= 0.05 { parts.append("\(cpu) CPU") }
        return parts.joined(separator: " · ")
    }
    private var tip: String {
        """
        Open localhost:\(String(server.ports[0]))
        \(server.shortFolder)
        Started \(server.started.formatted(date: .abbreviated, time: .shortened))
        Processor \(cpu), memory \(stats.memory.asMemory), process ID \(String(server.key.pid))
        """
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Button { open(server.url) } label: {
                    HStack(spacing: 10) {
                        StatusDot(busy: store.busy.contains(server.key), waiting: waiting)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(server.project).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                            Text(details).font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
                                .lineLimit(1).truncationMode(.tail)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: ":\(server.ports[0])" + (server.ports.count > 1 ? " +\(server.ports.count - 1)" : ""))
                            .font(.system(size: 12, weight: .medium, design: .rounded)).monospacedDigit()
                            .foregroundStyle(hovered ? .primary : .secondary)
                            .fixedSize()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointerStyle(.link)
                .help(tip)
                .accessibilityHint("Opens in your browser")

                if state == .stubborn {
                    Button("Force Stop", role: .destructive) { store.stop(server) }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small).foregroundStyle(.red)
                        .accessibilityLabel("Force stop \(server.project) on port \(String(server.ports[0]))")
                } else {
                    // Always there for the keyboard and VoiceOver, but drawn only under the pointer, so the list stays calm.
                    Button { store.stop(server) } label: {
                        Image(systemName: "stop.fill").font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 22, height: 22)
                            .background(Color.primary.opacity(0.1), in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(waiting)
                    .opacity(hovered && !waiting ? 1 : 0)
                    .help("Stop \(server.project)")
                    .accessibilityLabel("Stop \(server.project) on port \(String(server.ports[0]))")
                }
            }
            if let problem {
                Text(problem).font(.caption).foregroundStyle(.red).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 38)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(hovered ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onHover { inside in
            if inside { store.hovered = server.key } else if hovered { store.hovered = nil }
        }
        .contextMenu {
            ForEach(server.ports, id: \.self) { port in
                Button("Open localhost:\(String(port))") { open(URL(string: "http://localhost:\(port)")!) }
            }
            Button("Copy Address") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(server.url.absoluteString, forType: .string)
            }
            Button("Show Folder in Finder") { store.dismissPanel(); NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: server.folder)]) }
        }
    }
}

/// Programs listening on a port that aren't your dev servers (apps, helpers, tools), with every copy of one program
/// on a single row. Shown for reference, quieter than the servers, and never stopped from here.
struct OtherRow: View {
    @ObservedObject var store: ServerStore
    let group: [Server]
    @Environment(\.openURL) private var openURL
    private var first: Server { group[0] }
    private var ports: [Int] { group.flatMap(\.ports).sorted() }

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let app = first.app {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app)).resizable()
                } else {
                    Image(systemName: "terminal").font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
            }
            .frame(width: 20, height: 20)
            .frame(width: 28)
            HStack(spacing: 5) {
                Text(first.label).font(.system(size: 12)).lineLimit(1)
                if group.count > 1 { Text("×\(group.count)").font(.system(size: 11)).foregroundStyle(.tertiary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: ports.prefix(2).map { ":\($0)" }.joined(separator: " ") + (ports.count > 2 ? " +\(ports.count - 2)" : ""))
                .font(.system(size: 11, design: .rounded)).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
                .padding(.trailing, 32)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Color.primary.opacity(store.hoveredOther == first.key ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onHover { inside in
            if inside { store.hoveredOther = first.key } else if store.hoveredOther == first.key { store.hoveredOther = nil }
        }
        .contextMenu {
            ForEach(ports.prefix(6), id: \.self) { port in
                Button("Open localhost:\(String(port))") { openURL(URL(string: "http://localhost:\(port)")!); store.dismissPanel() }
            }
            Button("Copy Port") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(String(ports[0]), forType: .string)
            }
            if let app = first.app {
                Button("Show in Finder") { store.dismissPanel(); NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: app)]) }
            }
            if !first.isSystem {
                Divider()
                if first.app != nil {
                    Button("Quit \(first.label)") { store.stopOther(first) }
                } else {
                    ForEach(group) { other in
                        Button(group.count > 1 ? "Stop \(other.label) on :\(String(other.ports[0]))" : "Stop \(other.label)") { store.stopOther(other) }
                    }
                }
            }
        }
        .help(group.map { "\($0.name) (process \(String($0.key.pid))): \($0.ports.map(String.init).joined(separator: ", "))" }.joined(separator: "\n"))
    }
}

struct ServerList: View {
    @ObservedObject var store: ServerStore

    /// Every copy of a program together, in the order they first appear.
    private var otherGroups: [[Server]] {
        var order: [String] = [], byLabel: [String: [Server]] = [:]
        for other in store.others {
            if byLabel[other.label] == nil { order.append(other.label) }
            byLabel[other.label, default: []].append(other)
        }
        return order.map { byLabel[$0]! }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(store.servers) { ServerRow(store: store, server: $0).transition(.opacity) }
            if store.servers.isEmpty { Quiet() }
            if !store.others.isEmpty {
                Divider().padding(.horizontal, 8).padding(.vertical, 6)
                Text("Other Listening Processes")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    .padding(.horizontal, 8).padding(.bottom, 3)
                ForEach(otherGroups, id: \.[0].id) { OtherRow(store: store, group: $0) }
            }
        }
    }
}

struct PanelView: View {
    static let width: CGFloat = 340
    @ObservedObject var store: ServerStore

    /// Roughly how tall the list would be, to decide when it should scroll instead of running off the screen.
    private var listHeight: CGFloat { CGFloat(store.servers.count) * 46 + CGFloat(Set(store.others.map(\.label)).count) * 26 + 40 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Header(store: store).padding(.horizontal, 8).padding(.top, 3).padding(.bottom, 4)
            UpdateBanner(store: store)
            if listHeight > 520 {
                ScrollView { ServerList(store: store) }.frame(height: 520)
            } else {
                ServerList(store: store)
            }
            if store.loginProblem {
                Text("macOS didn’t change this. Try System Settings > General > Login Items.")
                    .font(.caption).foregroundStyle(.red).padding(8)
            }
        }
        .padding(6)
        .frame(width: Self.width)
    }
}

/// Updates live in the panel, so Meerkat never puts a window in front of your work by itself: a one-time question about
/// checking automatically, then a line when a new version is ready.
struct UpdateBanner: View {
    @ObservedObject var store: ServerStore
    @ObservedObject private var updater = Updater.shared

    var body: some View {
        if updater.asking {
            row("Check for updates automatically?", "Once a day, asking GitHub only for the newest version.") {
                Button("Don’t Check") { updater.answer(false) }
                Button("Check") { updater.answer(true) }.keyboardShortcut(.defaultAction)
            }
        } else if let status = updater.status {
            switch status {
            case .checking:
                row("Checking for updates…", nil) { ProgressView().controlSize(.small) }
            case .upToDate:
                row("Meerkat is up to date", "You have the newest version, \(updater.current).") {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.system(size: 16))
                }
            case .failed(let why):
                row("Couldn’t check for updates", why) {
                    Button("Try Again") { Task { await updater.check(manual: true) } }
                }
            }
        } else if let version = updater.available {
            row("Meerkat \(version) is available", nil) {
                Button("Details…") { store.dismissPanel(); updater.showAvailable() }.keyboardShortcut(.defaultAction)
            }
        }
    }

    private func row(_ title: String, _ detail: String?, @ViewBuilder buttons: () -> some View) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.medium))
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            buttons().controlSize(.small)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.06)))
        .padding(.horizontal, 2).padding(.bottom, 4)
    }
}

/// Nothing running: the menu bar's meerkat, peeking over the edge, and a line on what happens next.
struct Quiet: View {
    private static let peeking = Art.panelImage(poses: [Art.Pose(up: 1, peek: 1)], zoom: 2.4, ground: true)

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: Self.peeking).renderingMode(.template).foregroundStyle(.secondary)
                .frame(width: Art.width * 2.4, height: (Art.height + Art.headroom) * 2.4).clipped()
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("All quiet").font(.system(size: 13, weight: .semibold))
                Text("Start a dev server and a meerkat pops up to keep watch.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 8).padding(.top, 2).padding(.bottom, 8)
    }
}
