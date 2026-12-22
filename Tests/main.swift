import AppKit

// Meerkat's checks, built with the app's own code (./test.sh). They cover the two things that would hurt if they went
// wrong: an update that isn't really Meerkat replacing the app, and Stop signalling a process it shouldn't.
// usage: meerkat-test <work folder> [published Meerkat.zip]

var failures = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { failures += 1 } }
func section(_ title: String) { print("\n\(title)") }

let work = URL(fileURLWithPath: CommandLine.arguments[1])
let published = CommandLine.arguments.count > 2 ? URL(fileURLWithPath: CommandLine.arguments[2]) : nil
let fm = FileManager.default
try? fm.removeItem(at: work)
try! fm.createDirectory(at: work, withIntermediateDirectories: true)

@discardableResult
func run(_ path: String, _ args: [String], in folder: URL? = nil) -> Int32 {
    let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args
    if let folder { p.currentDirectoryURL = folder }
    p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
    try! p.run(); p.waitUntilExit(); return p.terminationStatus
}
func rejects(_ app: URL, _ current: String, as expected: Updater.Problem) -> Bool {
    do { try Updater.verify(app, newerThan: current); return false } catch let e as Updater.Problem { return "\(e)" == "\(expected)" } catch { return false }
}

// MARK: Versions

section("Versions: only a newer version counts as an update")
check(Updater.newer("1.0.1", than: "1.0.0"), "1.0.1 is newer than 1.0.0")
check(Updater.newer("1.10.0", than: "1.9.9"), "1.10.0 is newer than 1.9.9 (numbers, not text)")
check(Updater.newer("2", than: "1.9.9"), "2 is newer than 1.9.9")
check(!Updater.newer("1.0.0", than: "1.0.0"), "the same version isn't newer")
check(!Updater.newer("1.0", than: "1.0.0"), "1.0 and 1.0.0 are the same")
check(!Updater.newer("0.9.9", than: "1.0.0"), "an older version isn't newer (no rolling back)")
check(!Updater.newer("1.0.0-evil", than: "1.0.0"), "junk after a number doesn't make it newer")

// MARK: The download

section("The download: looked inside before anything is unpacked")
func zip(_ name: String, _ build: (URL) -> Void, args: [String] = ["-r", "-q"]) -> URL {
    let folder = work.appendingPathComponent("zip-\(name)")
    try! fm.createDirectory(at: folder, withIntermediateDirectories: true)
    build(folder)
    let out = work.appendingPathComponent("\(name).zip")
    run("/usr/bin/zip", args + [out.path] + (try! fm.contentsOfDirectory(atPath: folder.path)), in: folder)
    return out
}
func app(_ folder: URL, _ name: String = "Meerkat.app") {
    let contents = folder.appendingPathComponent("\(name)/Contents/MacOS")
    try! fm.createDirectory(at: contents, withIntermediateDirectories: true)
    try! Data("hello".utf8).write(to: contents.appendingPathComponent("Meerkat"))
}
check(Updater.safeArchive(zip("good") { app($0) }), "a plain Meerkat.app is accepted")
check(!Updater.safeArchive(zip("other") { app($0, "Other.app") }), "anything not called Meerkat.app is refused")
check(!Updater.safeArchive(zip("extra") { app($0); try! Data().write(to: $0.appendingPathComponent("extra.txt")) }), "a second thing beside the app is refused")
check(!Updater.safeArchive(zip("link", { f in
    app(f); try! fm.createSymbolicLink(atPath: f.appendingPathComponent("Meerkat.app/Contents/escape").path, withDestinationPath: "/etc")
}, args: ["-r", "-q", "-y"])), "a link inside is refused (it could point anywhere)")
// a name that climbs out of the folder it's unpacked into, written by hand since zip won't make one
let climb = work.appendingPathComponent("climb.zip")
run("/usr/bin/python3", ["-I", "-c", "import zipfile,sys; z=zipfile.ZipFile(sys.argv[1],'w'); z.writestr('Meerkat.app/Contents/MacOS/Meerkat','x'); z.writestr('Meerkat.app/../../evil','x'); z.close()", climb.path])
check(!Updater.safeArchive(climb), "a name with .. in it is refused")
let notZip = work.appendingPathComponent("not.zip"); try! Data("not a zip".utf8).write(to: notZip)
check(!Updater.safeArchive(notZip), "something that isn't a zip is refused")

// MARK: The signature

section("The signature: only Meerkat, signed by its developer and notarized, can replace it")
check(rejects(URL(fileURLWithPath: "/System/Applications/Calculator.app"), "0", as: .notOurs), "an app signed by someone else (Apple's Calculator) is refused")
let unsigned = work.appendingPathComponent("unsigned/Meerkat.app"); app(work.appendingPathComponent("unsigned"))
check(rejects(unsigned, "0", as: .notOurs), "an unsigned app is refused")
let adhoc = work.appendingPathComponent("adhoc/Meerkat.app")
try! fm.createDirectory(at: adhoc.deletingLastPathComponent(), withIntermediateDirectories: true)
try! fm.copyItem(at: URL(fileURLWithPath: "build/Meerkat.app"), to: adhoc)
run("/usr/bin/codesign", ["--force", "--sign", "-", adhoc.path])
check(rejects(adhoc, "0", as: .notOurs), "Meerkat signed by anyone but its developer (a local build) is refused")
let link = work.appendingPathComponent("link.app"); try! fm.createSymbolicLink(at: link, withDestinationURL: adhoc)
check(rejects(link, "0", as: .notOurs), "a link to an app is refused (it could be swapped after the check)")

if let published, fm.fileExists(atPath: published.path) {
    // the real thing: the newest published release, signed and notarized
    let out = work.appendingPathComponent("published")
    run("/usr/bin/ditto", ["-x", "-k", published.path, out.path])
    let real = out.appendingPathComponent("Meerkat.app")
    let version = (NSDictionary(contentsOf: real.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String) ?? "?"
    check(Updater.safeArchive(published), "the published Meerkat.zip passes the look inside")
    check((try? Updater.verify(real, newerThan: "0.0.1")) != nil, "the published Meerkat \(version) is accepted as an update to an older copy")
    check(rejects(real, version, as: .notNewer), "the same version isn't installed over itself")
    check(rejects(real, "99.0.0", as: .notNewer), "an older release can't replace a newer copy (no rolling back)")
    // change one file inside: the signature no longer holds
    let tampered = work.appendingPathComponent("tampered/Meerkat.app")
    try! fm.createDirectory(at: tampered.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! fm.copyItem(at: real, to: tampered)
    let icon = tampered.appendingPathComponent("Contents/Resources/Meerkat.icns")
    var bytes = try! Data(contentsOf: icon); bytes[bytes.count / 2] ^= 0xFF; try! bytes.write(to: icon)
    check(rejects(tampered, "0.0.1", as: .notOurs), "a published Meerkat with one byte changed is refused")
} else {
    print("  skip  the published Meerkat.zip wasn't downloaded (no network?), so the checks against a real release didn't run")
}

// MARK: Finding servers

section("Finding servers: a real one, from the process table")
let site = work.appendingPathComponent("kalahari-shop")
try! fm.createDirectory(at: site, withIntermediateDirectories: true)
let port = 18000 + Int.random(in: 0..<2000)
let server = Process()
server.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
server.arguments = ["-m", "http.server", String(port), "--bind", "127.0.0.1"]
server.currentDirectoryURL = site
server.standardOutput = FileHandle.nullDevice; server.standardError = FileHandle.nullDevice
try! server.run()
var found: ListeningProcess?
for _ in 0..<50 where found == nil {
    found = Scanner.listening().first { $0.ports.contains(port) }
    if found == nil { usleep(100_000) }
}
check(found != nil, "a python server on port \(port) is found")
if let found {
    check(found.key.pid == server.processIdentifier, "it's the right process")
    check(Scanner.isDevServer(found), "it counts as a dev server")
    check(found.tool == "http.server", "its tool reads http.server (\(found.tool))")
    check(found.folder.hasSuffix("/kalahari-shop"), "its folder is where it was started")
    check(Scanner.scan().servers.contains { $0.key == found.key }, "it's listed with the servers")

    section("Stop: only ever the exact process that was found")
    check(Scanner.isRunning(found.key), "it's running")
    let wrong = ProcessKey(pid: found.key.pid, startSeconds: found.key.startSeconds, startMicroseconds: found.key.startMicroseconds &+ 1)
    check(!Scanner.isRunning(wrong), "the same process number with another start time isn't taken for it")
    MainActor.assumeIsolated {
        let store = ServerStore()
        // what Stop would do if the number had been reused by something else since it was seen
        let impostor = Server(key: wrong, members: [wrong], ports: [port], name: "python3", tool: "http.server", folder: site.path, path: found.path, app: nil)
        store.stop(impostor)
        usleep(300_000)
        check(Scanner.isRunning(found.key), "Stop leaves a process alone when its start time doesn't match")
        let real = Server(key: found.key, members: [found.key], ports: [port], name: "python3", tool: "http.server", folder: site.path, path: found.path, app: nil)
        store.stop(real)
    }
    var gone = false
    for _ in 0..<50 where !gone { gone = !Scanner.isRunning(found.key); if !gone { usleep(100_000) } }
    check(gone, "Stop ends the process that was found")
}
if server.isRunning { server.terminate() }

// MARK: Servers that don't go quietly

section("Stop: a server that closes its port but keeps running isn't called stopped")
func python(_ code: String) -> Process {
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/python3"); p.arguments = ["-c", code]
    p.currentDirectoryURL = site; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
    try! p.run(); return p
}
let listen = "import os,signal,socket,time\ns=socket.socket(); s.bind(('127.0.0.1',%d)); s.listen()\n"
let wait = "end=time.time()+60\nwhile time.time()<end: time.sleep(0.1)"
// one stops listening when asked to quit, and stays; the other's main process quits but its worker ignores the request
let lingers = python(String(format: listen, port + 1) + "signal.signal(signal.SIGTERM, lambda *a: s.close())\n" + wait)
let leaves = python(String(format: listen, port + 2) + "if os.fork()==0: signal.signal(signal.SIGTERM, signal.SIG_IGN)\n" + wait)
MainActor.assumeIsolated {
    let store = ServerStore()
    store.start()
    func until(_ seconds: Double, _ done: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while !done() && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        return done()
    }
    @MainActor func on(_ port: Int) -> Server? { store.servers.first { $0.ports == [port] } }
    check(until(5) { on(port + 1) != nil && on(port + 2)?.members.count == 2 }, "both are found, one with its worker")
    if let a = on(port + 1), let b = on(port + 2) {
        store.stop(a); store.stop(b)
        check(until(3) { !Scanner.listening().contains { $0.ports.contains(port + 1) } }, "the first closes its port")
        _ = until(1.5) { false }
        check(lingers.isRunning && on(port + 1) != nil && store.notice.isEmpty, "it stays listed, not called stopped, while it's still running")
        check(until(8) { on(port + 1).map { store.stops[$0.key] == .stubborn } ?? false }, "Force Stop is offered for it")
        check(until(3) { on(port + 2).map { $0.key != b.key && store.stops[$0.key] == .stubborn } ?? false }, "and for a worker left behind by its main process")
        for server in [on(port + 1), on(port + 2)].compactMap({ $0 }) { store.stop(server) }
        check(until(5) { on(port + 1) == nil && on(port + 2) == nil }, "Force Stop ends both, and they leave the list")
        check(store.notice.hasPrefix("Stopped"), "only then does it say stopped")
    }
}
for p in [lingers, leaves] where p.isRunning { kill(p.processIdentifier, SIGKILL) }

// MARK: Telling dev servers from everything else

section("Telling dev servers from everything else")
func process(_ path: String, folder: String, _ args: [String] = []) -> ListeningProcess {
    ListeningProcess(key: ProcessKey(pid: 99999, startSeconds: 1, startMicroseconds: 0), parent: 1, ports: [3000], path: path, folder: folder,
                     arguments: args, tool: Scanner.tool(args))
}
let home = NSHomeDirectory()
check(Scanner.isDevServer(process("/opt/homebrew/bin/node", folder: "\(home)/Developer/app", ["node", "node_modules/.bin/vite"])), "node in a project folder is a dev server")
check(!Scanner.isDevServer(process("/Applications/Figma.app/Contents/MacOS/Figma", folder: "/")), "an app's own helper isn't")
check(!Scanner.isDevServer(process("/usr/libexec/rapportd", folder: "/")), "part of macOS isn't")
check(!Scanner.isDevServer(process("/opt/homebrew/bin/node", folder: "/")), "something started from / isn't")
check(!Scanner.isDevServer(process("/opt/homebrew/bin/node", folder: "\(home)/Library/Application Support/x")), "something running from ~/Library isn't")
check(!Scanner.isDevServer(process("/usr/local/bin/ssh", folder: "\(home)/Developer/app", ["ssh", "-L", "3000:x:80"])), "ssh port forwarding isn't")
check(Scanner.tool(["node", "/x/node_modules/.bin/vite"]) == "vite", "vite is named from node_modules/.bin")
check(Scanner.tool(["node", "/x/node_modules/@astrojs/cli/bin.js"]) == "@astrojs/cli", "a scoped package keeps its scope")
check(Scanner.tool(["python3", "-m", "http.server"]) == "http.server", "python -m names its module")
check(Scanner.tool(["node", "-e", "require('http')"]) == "", "inline code has no tool name")

check(Scanner.tool(["node", "--port", "3000", "server.js"]) == "server.js", "an option's value isn't taken for the script")
check(Scanner.tool(["api", "--token", "s3cret"]) == "", "a secret passed as an option is never shown")
check(Scanner.tool(["api", "-m", "s3cret"]) == "", "-m only names a module for python")
check(Scanner.tool(["hugo", "server", "--port", "3000"]) == "server", "a plain command keeps its name")
func at(_ path: String) -> Server {
    let key = ProcessKey(pid: 99999, startSeconds: 1, startMicroseconds: 0)
    return Server(key: key, members: [key], ports: [5432], name: "x", tool: "", folder: "/", path: path, app: nil)
}
check(at("/usr/libexec/rapportd").isSystem, "macOS's own programs can't be stopped")
check(!at("/usr/local/opt/postgresql/bin/postgres").isSystem, "Homebrew's on an Intel Mac can")

// MARK: The menu bar

section("The menu bar: the same width with one meerkat or five")
let one = Art.menuBarImage(poses: [Art.Pose(up: 1)], dark: true).size, five = Art.menuBarImage(poses: Array(repeating: Art.Pose(up: 1), count: 5), dark: true).size
check(one == five, "the item never changes width (\(one.width) pt)")
check(one.height <= 18, "it fits the menu bar's highlight (\(one.height) pt tall)")

print(failures == 0 ? "\nAll checks passed." : "\n\(failures) check\(failures == 1 ? "" : "s") failed.")
exit(failures == 0 ? 0 : 1)
