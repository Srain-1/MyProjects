import SwiftUI
import AppKit

extension ProjectLibrary {
    func add(_ store: Store) { choose(store, replacing: nil) }

    fileprivate func choose(_ store: Store, replacing project: LocalProject?) {
        store.modal = true
        defer { store.modal = false }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.level = .popUpMenu
        panel.prompt = project == nil ? "添加项目" : "重新选择"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            if let project { try replace(project, with: url) }
            else { try insert(url) }
            refreshPorts()
            store.flash(project == nil ? "已添加项目" : "已更新项目目录")
        } catch { store.flash(error.localizedDescription) }
    }

    fileprivate func terminal(_ url: URL, store: Store, service: ReportService? = nil) {
        let terminal = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
        NSWorkspace.shared.open([url], withApplicationAt: terminal, configuration: .init()) { _, error in
            guard let error else { return }
            Task { @MainActor in
                if let service { self.markPending(service, active: false) }
                store.flash("无法打开终端，" + error.localizedDescription)
            }
        }
    }

    fileprivate func launch(_ store: Store) {
        refreshPorts()
        let ready = ReportService.ready(states: states)
        guard !ready.isEmpty else {
            store.flash("端口已占用、正在启动或无法检测，已跳过")
            return
        }

        var commands = [(ReportService, String)]()
        var notes = [String]()
        for service in ready {
            do { commands.append((service, try service.command())) }
            catch { notes.append(error.localizedDescription) }
        }
        let guidance = notes.joined(separator: "\n\n")
        let alert = NSAlert()
        alert.window.level = .popUpMenu
        alert.messageText = commands.isEmpty ? "请先准备 Report-MES 运行环境" : "在终端启动 Report-MES？"
        if !commands.isEmpty {
            notes.append("仅在信任此项目时启动。每个服务在独立终端中运行，按 Control-C 停止。")
            if commands.contains(where: { $0.0 == .backend }) {
                notes.append("后端启动时可能建表或写入初始数据。若已启用 SQLite 镜像，后端还会启动同步并可能更新数据。请先核对数据库和镜像配置。")
            }
            notes += commands.map { $0.1 }
            let startTitle = commands.count == 1 ? "启动" + commands[0].0.title : "启动"
            alert.addButton(withTitle: startTitle)
            alert.addButton(withTitle: "取消").keyEquivalent = "\u{1b}"
        } else {
            alert.addButton(withTitle: "好")
        }
        if !guidance.isEmpty { alert.addButton(withTitle: "复制步骤") }
        alert.informativeText = notes.joined(separator: "\n\n")
        store.modal = true
        defer { store.modal = false }
        let response = alert.runModal()
        if !guidance.isEmpty && response == (commands.isEmpty ? .alertSecondButtonReturn : .alertThirdButtonReturn) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(guidance, forType: .string)
            store.flash("已复制准备步骤")
        }
        guard !commands.isEmpty, response == .alertFirstButtonReturn else { return }

        // The prompt may have been open while a different process acquired a port.
        for (service, command) in commands {
            refreshPorts()
            guard states[service] == .free, (try? service.command()) == command else {
                store.flash("\(service.title)端口或环境已变化，已跳过")
                continue
            }
            do {
                let file = FileManager.default.temporaryDirectory
                    .appendingPathComponent("Report-\(service.port)-\(UUID().uuidString).command")
                let script = "\(service.launchGuard)\n\(command)\n"
                try Data(script.utf8).write(to: file, options: .withoutOverwriting)
                try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
                markPending(service, active: true)
                terminal(file, store: store, service: service)
                Task {
                    try? await Task.sleep(for: .seconds(60))
                    try? FileManager.default.removeItem(at: file)
                }
            } catch { store.flash("无法准备启动命令，" + error.localizedDescription) }
        }
    }
}

struct ProjectPage: View {
    @ObservedObject var store: Store
    @ObservedObject var library: ProjectLibrary
    @State private var query = ""
    @State private var grid = false
    @State private var editing = false

    var body: some View {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = library.projects.filter {
            text.isEmpty || [$0.title, $0.subtitle, $0.path].contains { $0.localizedCaseInsensitiveContains(text) }
        }
        let favorite = visible.first(where: \.favorite)
        VStack(spacing: 12) {
            toolbar.padding(.bottom, 4)
            if let favorite { feature(favorite) }
            collection(visible.filter { !$0.favorite })
        }
        .padding(.top, 10)
        .frame(width: 556, height: 576)
        .task {
            while !Task.isCancelled {
                library.refreshPorts()
                do { try await Task.sleep(for: .seconds(3)) } catch { break }
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索项目", text: $query).textFieldStyle(.plain)
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.help("清空搜索")
                }
            }
            .font(.system(size: 16))
            .padding(.horizontal, 14).frame(height: 40).islandCard()
            HStack(spacing: 1) {
                ForEach([false, true], id: \.self) { tiles in
                    Button { grid = tiles } label: {
                        Image(systemName: tiles ? "square.grid.2x2" : "list.bullet")
                            .font(.system(size: 16)).frame(width: 37, height: 30)
                            .background(.white.opacity(grid == tiles ? 0.26 : 0), in: RoundedRectangle(cornerRadius: 9))
                    }.help(tiles ? "网格" : "列表")
                }
            }.padding(5).islandCard()
        }
    }

    private func identity(_ item: LocalProject, large: Bool = false) -> some View {
        let size: CGFloat = large ? 56 : 46
        return HStack(spacing: large ? 16 : 13) {
            Image(nsImage: item.isIsland ? NSApp.applicationIconImage : NSWorkspace.shared.icon(forFile: item.path))
                .resizable().scaledToFit().frame(width: size, height: size)
                .saturation(item.path == LocalProject.repository ? 0 : 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.system(size: large ? 22 : 17, weight: .bold))
                Text(item.subtitle).font(.system(size: large ? 15 : 14)).foregroundStyle(.secondary)
                    .truncationMode(.middle)
            }
            .lineLimit(1)
        }.help(item.path)
    }

    private func favoriteButton(_ item: LocalProject) -> some View {
        Button { library.toggleFavorite(item) } label: {
            Image(systemName: item.favorite ? "star.fill" : "star").font(.system(size: 17))
                .frame(width: 28, height: 28)
        }.help(item.favorite ? "取消收藏" : "设为顶部收藏")
    }

    private func feature(_ item: LocalProject) -> some View {
        VStack(spacing: 0) {
            HStack {
                identity(item, large: true)
                Spacer()
                if editing { editButtons(item) }
                favoriteButton(item)
            }.padding(.bottom, 14)
            if item.isReport && item.available {
                Divider()
                ForEach(ReportService.allCases, id: \.self) { service in
                    let state = library.states[service] ?? .unknown
                    HStack(spacing: 14) {
                        Image(systemName: state == .free ? "circle" : "circle.fill")
                            .foregroundStyle(state == .occupied ? Color.orange : Color.secondary)
                        Text(service.title)
                        Spacer()
                        switch state {
                        case .occupied: Text("端口占用").font(.caption).foregroundStyle(.orange)
                        case .pending: Text("启动中").font(.caption)
                        case .unknown: Text("未检测").font(.caption)
                        case .free: EmptyView()
                        }
                        Text("localhost:\(String(service.port))").fontDesign(.monospaced).foregroundStyle(.secondary)
                    }
                    .font(.system(size: 16)).frame(height: 43)
                    Divider().padding(.leading, 30)
                }
            }
            HStack(spacing: 13) {
                if item.available {
                    Button { open(item.url) } label: { Label("访达", systemImage: "folder").shortcut() }
                    Button { library.terminal(item.url, store: store) } label: {
                        Label("终端", systemImage: "terminal").shortcut()
                    }
                    Button { codex(item) } label: {
                        HStack { AgentMark(agent: .codex).frame(width: 17, height: 17); Text("Codex") }.shortcut()
                    }
                }
                if !item.available || item.isReport || item.site != nil {
                    action(item, primary: true)
                }
            }.padding(.top, 16)
        }
        .padding(20).islandCard()
        .contextMenu { menu(item) }
    }

    private func collection(_ items: [LocalProject]) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text("常用项目").font(.system(size: 18, weight: .bold))
                Spacer()
                Button(editing ? "完成" : "编辑") { editing.toggle() }
            }.frame(height: 50)
            Divider()
            if items.isEmpty {
                Text(query.isEmpty ? "点击下方「添加项目」选择文件夹" : "没有其他匹配的项目")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    if grid {
                        LazyVGrid(columns: [.init(.flexible()), .init(.flexible())], spacing: 10) {
                            ForEach(items) { item in
                                VStack(alignment: .leading, spacing: 8) {
                                    identity(item)
                                    HStack { controls(item) }
                                }.padding(12).islandCard().contextMenu { menu(item) }
                            }
                        }.padding(.vertical, 10)
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(items) { item in
                                HStack(spacing: 10) {
                                    identity(item)
                                    controls(item)
                                }
                                .frame(height: 63)
                                .contentShape(Rectangle())
                                .contextMenu { menu(item) }
                                if item.id != items.last?.id { Divider() }
                            }
                        }
                    }
                }
            }
        }.padding(.horizontal, 20).padding(.bottom, 5).islandCard()
    }

    @ViewBuilder private func controls(_ item: LocalProject) -> some View {
        Spacer(minLength: 2)
        if editing {
            favoriteButton(item)
            editButtons(item)
        } else {
            if item.isIsland && item.available && Bundle.main.bundleIdentifier == "local.sr.AgentIsland" {
                HStack(spacing: 7) {
                    Circle().fill(.green).frame(width: 8, height: 8)
                    Text("运行中").font(.system(size: 14))
                }.padding(.trailing, 9)
            }
            action(item)
        }
    }

    @ViewBuilder private func editButtons(_ item: LocalProject) -> some View {
        Button { library.choose(store, replacing: item) } label: {
            Image(systemName: "folder.badge.gearshape").frame(width: 28, height: 28)
        }.help("重新选择目录")
        Button { library.remove(item) } label: {
            Image(systemName: "minus.circle").frame(width: 28, height: 28)
        }.help("从列表移除，保留本机文件")
    }

    private func action(_ item: LocalProject, primary: Bool = false) -> some View {
        let launch = item.isReport || item.site != nil
        let title = item.available ? (launch ? (primary ? "一键启动" : "启动") : "打开") : "重新选择"
        return Button {
            guard item.available else { library.choose(store, replacing: item); return }
            if item.isReport { library.launch(store) }
            else { open(item.site ?? item.url) }
        } label: {
            HStack(spacing: 7) {
                if primary && launch && item.available { Image(systemName: "play.fill") }
                Text(title)
                if !primary { Image(systemName: launch && item.available ? "play" : "arrow.up.right") }
            }
            .font(.system(size: primary ? 16 : 14, weight: primary ? .bold : .medium))
            .padding(.horizontal, primary ? 21 : 13).frame(minWidth: primary ? 166 : 76, minHeight: primary ? 40 : 31)
            .foregroundStyle(primary ? Color.black : .white)
            .background(primary ? Color.white : .clear, in: Capsule()).modifier(Chip())
        }
    }

    @ViewBuilder private func menu(_ item: LocalProject) -> some View {
        Button("项目用量分析") { store.openStudio(item.path) }
        if item.available {
            Button("在访达中打开") { open(item.url) }
            Button("在终端中打开") { library.terminal(item.url, store: store) }
            Button("使用 Codex") { codex(item) }
        }
        Button(item.favorite ? "取消收藏" : "设为顶部收藏") { library.toggleFavorite(item) }
        Button("重新选择目录") { library.choose(store, replacing: item) }
        Divider()
        Button("从列表移除，保留文件") { library.remove(item) }
    }

    private func open(_ url: URL) {
        if !NSWorkspace.shared.open(url) { store.flash("无法打开，请检查项目目录") }
    }

    private func codex(_ item: LocalProject) {
        store.directory = item.path
        store.compose(.codex)
    }
}

private extension View {
    func shortcut() -> some View {
        frame(maxWidth: .infinity, minHeight: 40).modifier(Chip(selected: false))
    }
}
