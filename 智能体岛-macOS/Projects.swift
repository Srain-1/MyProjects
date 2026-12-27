import Foundation
import Combine

struct LocalProject: Codable, Identifiable {
    let id: UUID
    var path: String
    var favorite = false

    static let report = "/Users/software/Report-MES"
    static let space = report + "/ai-space"
    static let island: String = {
        let bundled = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        if FileManager.default.fileExists(atPath: bundled.appendingPathComponent("Core.swift").path) {
            return bundled.path
        }
        return NSHomeDirectory() + "/Documents/GitHub/MyProjects/智能体岛-macOS"
    }()
    static let repository = URL(fileURLWithPath: island).deletingLastPathComponent().path

    var url: URL { URL(fileURLWithPath: path) }
    var available: Bool { Self.directory(url) != nil }
    var isReport: Bool { path == Self.report }
    var isIsland: Bool { path == Self.island }
    var site: URL? {
        path == Self.space ? Self.index(in: url.appendingPathComponent("dist")) : nil
    }
    static func index(in dist: URL) -> URL? {
        let index = dist.appendingPathComponent("index.html")
        guard index.resolvingSymlinksInPath().path == index.path,
              (try? index.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { return nil }
        return index
    }
    var title: String {
        if isIsland { return "智能体岛" }
        if path == Self.space { return "AI 空间" }
        return url.lastPathComponent
    }
    var subtitle: String {
        guard available else { return "目录失效 · 重新选择" }
        switch path {
        case Self.report: return "生产报工系统"
        case Self.island: return "Swift  ·  macOS"
        case Self.repository: return "GitHub 仓库"
        case Self.space: return "Web 应用"
        default: return path
        }
    }

    static func directory(_ url: URL) -> String? {
        var isDirectory: ObjCBool = false
        guard url.isFileURL, FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
              isDirectory.boolValue else { return nil }
        return url.standardizedFileURL.resolvingSymlinksInPath().path
    }
}

enum PortState {
    case free, occupied, pending, unknown

    // Check the same IPv4 loopback binding as the launch commands. An occupied
    // port alone cannot establish which application owns it.
    static func probe(_ port: UInt16) -> Self {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return .unknown }
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = INADDR_LOOPBACK.bigEndian
        return withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                if bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0 { return .free }
                return errno == EADDRINUSE ? .occupied : .unknown
            }
        }
    }
}

enum ReportService: CaseIterable {
    case frontend, backend
    var title: String { self == .frontend ? "前端服务" : "后端服务" }
    var port: UInt16 { self == .frontend ? 5173 : 8000 }
    var folder: String { LocalProject.report + (self == .frontend ? "/frontend/dist" : "/backend") }
    var arguments: [String] {
        self == .frontend
            ? ["-I", "-m", "http.server", String(port), "--bind", "127.0.0.1"]
            : ["-m", "uvicorn", "app.main:app", "--host", "127.0.0.1", "--port", String(port)]
    }

    static func ready(states: [Self: PortState]) -> [Self] {
        allCases.filter { states[$0] == .free }
    }

    private var lockName: String { "local.sr.AgentIsland.Report-\(port).lock" }

    // The command file lives in the user's temporary directory. Keep the
    // descriptor across exec, so even a slow process owns the lock until exit.
    var launchGuard: String {
        """
        #!/bin/zsh -f
        umask 077
        lock="${0:A:h}/\(lockName)"
        [[ ! -L "$lock" ]] && : >> "$lock" || exit 1
        zmodload zsh/system || exit 1
        zsystem flock -t 0 -e "$lock" || { print -u2 '服务正在启动或无法取得启动锁'; exit 75; }
        """
    }

    func hasLaunchLock(in directory: URL = FileManager.default.temporaryDirectory) -> Bool {
        let fd = open(directory.appendingPathComponent(lockName).path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var lock = flock()
        lock.l_type = Int16(F_WRLCK)
        lock.l_whence = Int16(SEEK_SET)
        return fcntl(fd, F_GETLK, &lock) == 0 && lock.l_type != F_UNLCK
    }

    // http.server follows symlinks, including ones pointing outside dist.
    static func safePreview(_ root: URL) -> Bool {
        let index = root.appendingPathComponent("index.html")
        var readable = true
        guard (try? index.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
              let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isSymbolicLinkKey],
                                                         errorHandler: { _, _ in readable = false; return false }) else { return false }
        for case let url as URL in files {
            guard !url.lastPathComponent.hasPrefix("."),
                  (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false else { return false }
        }
        return readable
    }

    // All tokens and paths here are fixed. No selected folder, manifest script
    // or saved preference is ever interpolated into shell source.
    func command() throws -> String {
        let fm = FileManager.default
        guard LocalProject.directory(URL(fileURLWithPath: folder)) == folder else {
            throw ProjectError("请检查项目目录 \(folder)，不支持重定向的服务目录。")
        }
        let executable: String
        switch self {
        case .frontend:
            guard Self.safePreview(URL(fileURLWithPath: folder)) else {
                throw ProjectError("请检查 frontend/dist/index.html 和静态资源，预览目录内不能包含隐藏文件或符号链接。")
            }
            guard fm.isExecutableFile(atPath: "/usr/bin/python3") else {
                throw ProjectError("前端预览需要 /usr/bin/python3，请先安装 Xcode 命令行工具。")
            }
            executable = "/usr/bin/python3"
        case .backend:
            guard fm.fileExists(atPath: folder + "/app/main.py") else {
                throw ProjectError("后端缺少 backend/app/main.py，请检查项目。")
            }
            guard let environment = [".venv-mac/bin", ".venv/bin"].first(where: {
                fm.isExecutableFile(atPath: folder + "/" + $0 + "/python") &&
                fm.isExecutableFile(atPath: folder + "/" + $0 + "/uvicorn")
            }) else {
                throw ProjectError("后端缺少 macOS 环境。在 backend 中运行 python3 -m venv .venv-mac，再运行 .venv-mac/bin/python -m pip install -r requirements.txt。")
            }
            executable = "./" + environment + "/python"
        }
        return "cd '\(folder)' && exec " + ([executable] + arguments).joined(separator: " ")
    }
}

struct ProjectError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

@MainActor final class ProjectLibrary: ObservableObject {
    private let defaults: UserDefaults?
    private let key = "island.projects.v1"
    @Published private(set) var projects: [LocalProject] = [] {
        didSet {
            if let data = try? JSONEncoder().encode(projects) { defaults?.set(data, forKey: key) }
        }
    }
    @Published private(set) var states: [ReportService: PortState] = [:]
    private var pending: [ReportService: Date] = [:]

    init(testing: Bool = false) {
        defaults = testing ? nil : .standard
        guard let defaults else { return }
        if let data = defaults.data(forKey: key) {
            projects = (try? JSONDecoder().decode([LocalProject].self, from: data)) ?? []
        } else {
            for path in [LocalProject.report, LocalProject.island, LocalProject.repository, LocalProject.space] {
                try? insert(URL(fileURLWithPath: path), favorite: path == LocalProject.report)
            }
        }
    }

    private func validated(_ url: URL, except id: UUID? = nil) throws -> String {
        guard let path = LocalProject.directory(url) else { throw ProjectError("请选择有效的项目文件夹") }
        guard !projects.contains(where: { item in
            item.id != id && (item.path == path || LocalProject.directory(item.url) == path)
        }) else { throw ProjectError("该项目已在列表中") }
        return path
    }

    func insert(_ url: URL, favorite: Bool = false) throws {
        projects.append(LocalProject(id: UUID(), path: try validated(url), favorite: favorite))
    }

    func replace(_ project: LocalProject, with url: URL) throws {
        guard let i = projects.firstIndex(where: { $0.id == project.id }) else { return }
        projects[i].path = try validated(url, except: project.id)
    }

    func toggleFavorite(_ project: LocalProject) {
        let selected = projects.first(where: { $0.id == project.id })?.favorite == false
        projects = projects.map { item in
            var updated = item
            updated.favorite = selected && item.id == project.id
            return updated
        }
    }

    func remove(_ project: LocalProject) {
        projects.removeAll { $0.id == project.id }
    }

    func refreshPorts() {
        guard defaults != nil, projects.contains(where: \.isReport) else { return }
        var next = [ReportService: PortState]()
        for service in ReportService.allCases {
            let state = PortState.probe(service.port)
            if state == .occupied || (pending[service] ?? .distantPast) <= Date() { pending[service] = nil }
            let waiting = state == .free && (pending[service] != nil || service.hasLaunchLock())
            next[service] = waiting ? .pending : state
        }
        if states != next { states = next }
    }

    func markPending(_ service: ReportService, active: Bool) {
        pending[service] = active ? Date().addingTimeInterval(15) : nil
        refreshPorts()
    }
}
