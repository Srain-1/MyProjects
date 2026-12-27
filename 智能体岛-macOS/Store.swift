import SwiftUI
import AppKit

enum Page { case overview, detail, task, result, settings, history }

@MainActor final class Store: ObservableObject {
    @Published var page = Page.detail
    @Published var agent = Provider.codex
    @Published var days = 30
    @Published var records = [Record]()
    // Local Codex telemetry is never persisted with user-created tasks.
    @Published var localUsage = [Record]()
    @Published var localStatus = "正在同步"
    @Published var localScanDate: Date?
    @Published var includeLocal = true {
        didSet {
            guard !testing else { return }
            UserDefaults.standard.set(!includeLocal, forKey:"workbenchOnly")
            if includeLocal { Task { await refreshLocal() } }
        }
    }
    private let localMeter = CodexMeter()
    private var scanning = false
    var usageRecords: [Record] { includeLocal ? records + localUsage : records }
    var localLabel:String {
        if !includeLocal { return "仅工作台" }
        return localStatus.isEmpty ? "本机 + 工作台" : localStatus
    }
    @Published var quota: Quota?
    @Published var draft = ""
    @Published var directory: String
    @Published var busy = false
    @Published var now = Date()
    @Published var refreshed = Date()
    @Published var refreshing = false
    @Published var selected: UUID?
    @Published var expanded = true
    @Published var pinned = false
    @Published var notice = ""
    @Published var quotaError = ""
    @Published var notch: CGFloat = 0
    @Published var scale: CGFloat = 1
    var modal = false
    var onResize: () -> Void = {}
    private let testing: Bool
    private var canSave = true
    private var job: Task<Void,Never>?
    private var refreshTask: Task<Void,Never>?
    private var messageTask: Task<Void,Never>?
    private var previous = Page.overview
    private var beforeResult = Page.task

    typealias Operation = (Record, Rates) async throws -> Record
    private let operation: Operation?
    init(testing: Bool = false, operation: Operation? = nil) {
        self.operation = operation
        self.testing = testing
        let defaults = UserDefaults.standard
        let project = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().path
        directory = defaults.string(forKey:"folder") ?? (FileManager.default.fileExists(atPath:project + "/Core.swift") ? project : NSHomeDirectory() + "/Documents")
        guard !testing else { return }
        includeLocal = !defaults.bool(forKey:"workbenchOnly")
        pinned = defaults.bool(forKey:"pinned")
        do { records = try History.load() } catch {
            canSave = false
            notice = "历史记录读取失败，已暂停写入。请检查本机的 history.json。"
        }
    }

    func flash(_ text:String) {
        notice = text
        messageTask?.cancel()
        messageTask = Task {
            do { try await Task.sleep(for: .seconds(4)); notice = "" } catch {}
        }
    }

    func toggle() {
        expanded.toggle()
        onResize()
    }

    func select(_ choice: Provider?) {
        if let choice {
            agent = choice
            if page != .task { page = .detail }
        } else { page = .overview }
    }

    func compose(_ choice: Provider) {
        agent = choice
        page = .task
    }

    func openRecord(_ record: Record) {
        if page != .result { beforeResult = page }
        selected = record.id
        page = .result
    }
    func openHistory() { page = .history }
    func settings() {
        if page == .settings { back(); return }
        previous = page
        page = .settings
    }
    func back() {
        switch page {
        case .settings: page = previous
        case .result: page = beforeResult
        case .history, .overview, .detail: page = .task
        case .task: page = .overview
        }
    }
    func pickFolder() {
        modal = true
        defer { modal = false }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = URL(fileURLWithPath: directory)
        panel.prompt = "选择项目"
        panel.level = .popUpMenu
        if panel.runModal() == .OK, let url = panel.url {
            directory = url.path
            UserDefaults.standard.set(directory, forKey:"folder")
        }
    }
    func available(_ p:Provider) -> Bool { testing ? operation != nil : Runner.available(p) }
    func rates(_ p: Provider) -> Rates {
        guard let data = UserDefaults.standard.data(forKey:"rate."+p.rawValue) else { return Rates() }
        return (try? JSONDecoder().decode(Rates.self,from:data)) ?? Rates()
    }
    func model(_ p:Provider) -> String {
        UserDefaults.standard.string(forKey:"model."+p.rawValue) ?? (p == .deepseek ? "deepseek-flash" : "")
    }
    func saveSettings(_ p:Provider, model:String, rates:Rates, secret:String) throws {
        if testing { return }
        if p == .deepseek && !secret.isEmpty { try Runner.saveKey(secret) }
        let defaults = UserDefaults.standard
        let model = (p == .deepseek && model.isEmpty) ? "deepseek-flash" : model
        defaults.set(try JSONEncoder().encode(rates),forKey:"rate."+p.rawValue)
        defaults.set(model,forKey:"model."+p.rawValue)
        for index in records.indices where records[index].agent == p && records[index].cost == nil && records[index].model == model {
            records[index].cost = records[index].usage?.cost(rates)
        }
        guard save() else { return }
        flash("已保存 \(p.rawValue) 设置")
    }
    @discardableResult func refreshLocal() async -> Bool {
        guard includeLocal, !testing, !scanning else { return false }
        scanning = true
        defer { scanning = false }
        do {
            let fresh = try await localMeter.scan()
            localUsage = fresh
            localStatus = fresh.isEmpty ? "无本机用量" : ""
            now = Date()
            localScanDate = now
            return true
        } catch {
            localStatus = localUsage.isEmpty ? "本机读取失败" : "上次同步数据"
            return false
        }
    }

    func refresh(manual:Bool = false) {
        now = Date()
        if let quota, quota.reset <= now { self.quota = nil }
        guard !testing, !refreshing else { return }
        refreshing = true
        refreshTask = Task {
            defer { refreshing = false; refreshed = Date(); now = refreshed }
            async let request = Runner.quota()
            let loaded = await refreshLocal()
            let source = includeLocal ? (loaded ? "已更新本机用量" : localStatus) : "已更新工作台用量"
            do {
                quota = try await request
                quotaError = ""
                if manual { flash(source + "，已获取 Codex 周额度") }
            } catch {
                quota = nil
                quotaError = error.localizedDescription
                if manual { flash(source + "，未能获取 Codex 周额度") }
            }
        }
    }
    @discardableResult private func save() -> Bool {
        guard !testing else { return true }
        guard canSave else { flash("无法写入历史记录，请先检查本地文件。"); return false }
        do { try History.save(records); return true }
        catch { flash("保存失败，\(error.localizedDescription)"); return false }
    }
    func send() {
        let text = draft.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !busy, !text.isEmpty else { return }
        guard available(agent) else { settings(); flash("请先在设置中连接 \(agent.rawValue)"); return }
        if agent != .deepseek {
            var folder:ObjCBool = false
            guard FileManager.default.fileExists(atPath: directory,isDirectory:&folder), folder.boolValue else {
                flash("请先选择有效的项目文件夹"); return
            }
        }
        var record = Record(agent:agent,prompt:text,directory:directory)
        record.model = model(agent)
        let pricing = rates(agent)
        now = Date()
        records.insert(record,at:0)
        guard save() else { records.removeFirst(); return }
        draft = ""
        busy = true
        openRecord(record)
        job = Task {
            var result = record
            do {
                if let operation { result = try await operation(record,pricing) }
                else { result = try await Runner.execute(record,rates:pricing) }
            } catch {
                result.state = Task.isCancelled ? .stopped : .failure
                result.reply = Task.isCancelled ? "任务已停止。" : error.localizedDescription
            }
            if let i = records.firstIndex(where: { $0.id == record.id }) { records[i] = result }
            now = Date()
            busy = false
            job = nil
            save()
            if record.agent == .codex && !Task.isCancelled { refresh() }
        }
    }
    func stop() { job?.cancel() }
    func shutdown() { stop(); refreshTask?.cancel() }
}
