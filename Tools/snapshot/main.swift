import AppKit
import SwiftUI
// Draws the README pictures from Meerkat's real panel (Views.swift) and menu bar meerkats (Art.swift), with made-up
// servers so nothing from the Mac that draws them gets in. Built and run by Tools/snapshot/snapshot.sh.
// usage: snapshot <out folder>
let out = CommandLine.arguments[1]
let now = Date().timeIntervalSince1970

func server(_ pid: pid_t, _ ago: Double, _ ports: [Int], _ name: String, _ tool: String, _ project: String, _ path: String) -> Server {
    let k = ProcessKey(pid: pid, startSeconds: UInt64(now - ago), startMicroseconds: 0)
    return Server(key: k, members: [k], ports: ports, name: name, tool: tool,
                  folder: project.isEmpty ? "" : "/Users/nick/Developer/\(project)", path: path, app: nil)
}
let servers = [
    server(4120, 42 * 60, [5173], "node", "vite", "kalahari-shop", "/opt/homebrew/bin/node"),
    server(5333, 48 * 60, [3000], "node", "next", "burrow-api", "/opt/homebrew/bin/node"),
    server(6021, 3 * 3600 + 5 * 60, [4321], "bun", "astro", "lookout-blog", "/opt/homebrew/bin/bun"),
    server(7488, 6 * 60, [8000], "python3", "http.server", "sandbox-docs", "/opt/homebrew/bin/python3"),
]
let others = [
    server(812, 9 * 86400, [5432], "postgres", "", "", "/opt/homebrew/opt/postgresql@17/bin/postgres"),
    server(845, 9 * 86400, [6379], "redis-server", "", "", "/opt/homebrew/bin/redis-server"),
]

func save(_ image: CGImage, _ file: String) {
    try! NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
}

MainActor.assumeIsolated {
    let store = ServerStore()
    let mb: UInt64 = 1_048_576
    store.show(servers, others: others, busy: [servers[0].key],
               stats: [servers[0].key: .init(cpu: 0.03, memory: 182 * mb), servers[1].key: .init(cpu: 0.01, memory: 341 * mb),
                       servers[2].key: .init(cpu: 0.0, memory: 96 * mb), servers[3].key: .init(cpu: 0.0, memory: 21 * mb)],
               hovered: servers[1].key)
    for dark in [true, false] {
        let view = PanelView(store: store)
            .fixedSize(horizontal: false, vertical: true)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(white: dark ? 0.14 : 0.965)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
            .padding(24)
            .environment(\.colorScheme, dark ? .dark : .light)
        let r = ImageRenderer(content: view)
        r.scale = 2
        save(r.cgImage!, "\(out)/panel-\(dark ? "dark" : "light").png")
    }
}

