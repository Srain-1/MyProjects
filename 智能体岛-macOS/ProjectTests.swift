import Foundation

@main struct ProjectTests {
    @MainActor static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: root) }
        let folder = root.appendingPathComponent("a ' $(echo hi)")
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        let alias = root.appendingPathComponent("alias")
        try fm.createSymbolicLink(at: alias, withDestinationURL: folder)
        let file = root.appendingPathComponent("file")
        try Data().write(to: file)
        let library = ProjectLibrary(testing: true)
        precondition(library.projects.isEmpty)
        try library.insert(folder)
        precondition((try? library.insert(alias)) == nil)
        precondition((try? library.insert(file)) == nil)
        precondition((try? library.insert(root.appendingPathComponent("missing"))) == nil)
        precondition(library.projects.count == 1)
        let project = library.projects[0]
        precondition(!project.isReport)
        library.toggleFavorite(project)
        precondition(library.projects[0].favorite)
        try fm.removeItem(at: folder)
        precondition(!project.available)
        try library.replace(project, with: root)
        precondition(library.projects[0].available && library.projects[0].favorite)
        library.remove(project)
        precondition(library.projects.isEmpty && fm.fileExists(atPath: root.path))

        let dist = root.appendingPathComponent("dist").resolvingSymlinksInPath()
        try fm.createDirectory(at: dist, withIntermediateDirectories: false)
        let index = dist.appendingPathComponent("index.html")
        try Data().write(to: index)
        precondition(LocalProject.index(in: dist) != nil)
        try fm.removeItem(at: index)
        try fm.createSymbolicLink(at: index, withDestinationURL: file)
        precondition(LocalProject.index(in: dist) == nil)
        try fm.removeItem(at: index)
        try fm.createDirectory(at: index, withIntermediateDirectories: false)
        precondition(LocalProject.index(in: dist) == nil)
        try fm.removeItem(at: dist)

        let front = ReportService.frontend, back = ReportService.backend
        precondition(front.folder == LocalProject.report + "/frontend/dist")
        precondition(front.arguments == ["-I", "-m", "http.server", "5173", "--bind", "127.0.0.1"])
        precondition(!ReportService.safePreview(root))
        try Data("ok".utf8).write(to: root.appendingPathComponent("index.html"))
        try fm.removeItem(at: alias)
        precondition(ReportService.safePreview(root))
        try fm.createSymbolicLink(at: dist, withDestinationURL: root)
        precondition(LocalProject.index(in: dist) == nil)
        try fm.removeItem(at: dist)
        try fm.createDirectory(at: dist, withIntermediateDirectories: false, attributes: [.posixPermissions: 0])
        precondition(!ReportService.safePreview(root))
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dist.path)
        try fm.removeItem(at: dist)
        let secret = root.appendingPathComponent(".env")
        try Data().write(to: secret)
        precondition(!ReportService.safePreview(root))
        try fm.removeItem(at: secret)
        try fm.createSymbolicLink(at: alias, withDestinationURL: root.deletingLastPathComponent())
        precondition(!ReportService.safePreview(root))
        precondition(back.arguments == ["-m", "uvicorn", "app.main:app", "--host", "127.0.0.1", "--port", "8000"])
        precondition(ReportService.ready(states: [front: .occupied, back: .free]) == [back])
        precondition(ReportService.ready(states: [front: .pending, back: .unknown]).isEmpty)
        precondition(ReportService.ready(states: [:]).isEmpty)
        // Reserve an ephemeral loopback port without ever starting a project.
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        precondition(fd >= 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = INADDR_LOOPBACK.bigEndian
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                precondition(bind(fd, $0, length) == 0)
                precondition(getsockname(fd, $0, &length) == 0)
            }
        }
        let port = UInt16(bigEndian: address.sin_port)
        precondition(PortState.probe(port) == .occupied)
        close(fd)
        precondition(PortState.probe(port) == .free)
        try slowLaunch(in: root)
        print("PASS projects — paths, favorites, recovery, safe previews, launch arguments, port conflicts and slow launches")
    }

    // Keep a mock command alive over stdin, without ever binding a service port.
    static func slowLaunch(in root: URL) throws {
        let service = ReportService.backend
        let script = root.appendingPathComponent("fake.command")
        try Data((service.launchGuard + "\nexec /bin/cat\n").utf8).write(to: script)
        func start(_ input: Pipe? = nil) throws -> Process {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/zsh")
            process.arguments = ["-f", script.path]
            process.standardInput = input ?? FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            return process
        }
        let pipe = Pipe()
        let first = try start(pipe)
        for _ in 0..<100 where !service.hasLaunchLock(in: root) { Thread.sleep(forTimeInterval: 0.01) }
        precondition(service.hasLaunchLock(in: root) && !ReportService.frontend.hasLaunchLock(in: root))
        let second = try start()
        second.waitUntilExit()
        precondition(second.terminationStatus == 75 && first.isRunning)
        try pipe.fileHandleForWriting.close()
        first.waitUntilExit()
        precondition(!service.hasLaunchLock(in: root))
        let retry = try start()
        retry.waitUntilExit()
        precondition(retry.terminationStatus == 0)
    }
}
