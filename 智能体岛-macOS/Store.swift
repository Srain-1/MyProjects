import SwiftUI
import AppKit

enum Page {
    case overview, tasks, usage, projects, settings, detail, task, result, history
    var section: Page {
        switch self {
        case .detail: return .usage
        case .task, .result, .history: return .tasks
        default: return self
        }
    }
}

@MainActor final class Store: ObservableObject {
    let system = System14()
    @Published var studioProject: String?
    var openStudio: (String?) -> Void = { _ in }
    var showIsland: () -> Void = {}
    @Published var monthlyBudget: Double = 0 {
        didSet { if !testing { UserDefaults.standard.set(monthlyBudget, forKey: "monthlyBudgetUSD") } }
    }
    @Published var budgetThreshold = 80 {
        didSet { if !testing { UserDefaults.standard.set(budgetThreshold, forKey: "budgetThreshold") } }
    }
    @discardableResult func setBudget(_ input: String) -> Bool {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.range(of: #"^[0-9]{1,9}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
              let value = Double(text), value.isFinite else { return false }
        monthlyBudget = value
        return true
    }
    private var completionTimer: Task<Void, Never>?
    @Published private var completionText: String?
    var capsuleMessage: String? {
        guard !busy, pending == nil, quotaWarning == nil else { return nil }
        return completionText
    }
    func reportCompletion(_ state: Record.State, tokens: Int?) {
        completionTimer?.cancel()
        completionText = state.rawValue + (tokens.map { " · " + shortNumber($0) + " Token" } ?? "")
        completionTimer = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            self?.completionText = nil
        }
    }

    @Published var page = Page.overview
    @Published var agent = Provider.codex
    @Published var days = 30
    @Published var trendDays = 1
    @Published var warningThreshold = 20 {
        didSet {
            if !testing { UserDefaults.standard.set(warningThreshold, forKey:"quotaWarningPercent") }
        }
    }
    var quotaWarning: (label:String, remaining:Int)? {
        guard warningThreshold > 0 else { return nil }
        let windows: [(String,QuotaWindow?)] = [("5 小时",fiveHour),("每周",weekly)]
        return windows.compactMap { label, value -> (String,Int)? in
            guard let value, value.remaining <= warningThreshold else { return nil }
            return (label,value.remaining)
        }.min { $0.1 < $1.1 }
    }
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
    @Published var localClaude = [Record]()
    @Published var claudeStatus = ""
    private var claudeMeter = ClaudeMeter14()
    @Published var claudeEnabled = false {
        didSet {
            guard !testing else { return }
            UserDefaults.standard.set(claudeEnabled, forKey:"claudeLocalUsage")
            if claudeEnabled {
                claudeStatus = "正在同步"
                Task { await refreshLocal() }
            } else {
                localClaude = []
                claudeMeter = ClaudeMeter14()
                claudeStatus = ""
            }
        }
    }
    var usageRecords: [Record] {
        let rows = includeLocal ? records + localUsage : records
        return claudeEnabled ? rows + localClaude : rows
    }
    var localLabel:String {
        if !includeLocal { return "仅工作台" }
        return localStatus.isEmpty ? "本机 + 工作台" : localStatus
    }
    @Published var quota: Quota?
    var weekly: QuotaWindow? {
        guard let value = quota?.weekly, value.reset > now else { return nil }
        return value
    }
    var fiveHour: QuotaWindow? {
        guard let value = quota?.fiveHour, value.reset > now else { return nil }
        return value
    }
    @Published private(set) var pending: Record?
    var running: Record? { records.first { $0.state == .running } }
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
    @Published var canvasExpanded = true
    @Published var collapsedInset: CGFloat = 0
    private var collapseTask: Task<Void, Never>?
    let testing: Bool
    private var canSave = true
    private var job: Task<Void,Never>?
    private var refreshTask: Task<Void,Never>?
    private var messageTask: Task<Void,Never>?
    private var previous = Page.overview
    private var beforeHistory = Page.tasks
    private var beforeResult = Page.tasks
    private var beforeCompose = Page.overview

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
        claudeEnabled = defaults.bool(forKey:"claudeLocalUsage")
        warningThreshold = defaults.object(forKey:"quotaWarningPercent") as? Int ?? 20
        monthlyBudget = max(0, defaults.double(forKey:"monthlyBudgetUSD"))
        let alert = defaults.integer(forKey:"budgetThreshold")
        budgetThreshold = [80,90,100].contains(alert) ? alert : 80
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
        setExpanded(!expanded)
    }

    func setExpanded(_ open: Bool) {
        collapseTask?.cancel()
        let animate = !testing && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if open || !animate {
            canvasExpanded = open
            onResize()
        }
        if animate {
            withAnimation(open ? .spring(duration:0.36,bounce:0.12) : .easeInOut(duration:0.22)) {
                expanded = open
            }
        } else { expanded = open }
        if !open && animate {
            // Keep the panel tall just until the closing transition has completed.
            collapseTask = Task { [weak self] in
                do { try await Task.sleep(for:.milliseconds(230)) } catch { return }
                guard let self, !self.expanded else { return }
                self.canvasExpanded = false
                self.onResize()
            }
        }
    }

    func navigate(_ target: Page) {
        if target == .settings, page != .settings { previous = page }
        page = target
    }

    func select(_ choice: Provider?) {
        guard let choice else { page = .usage; return }
        agent = choice
        if page == .usage || page == .detail { page = .detail }
    }

    func compose(_ choice: Provider) {
        // Reopening the composer via the capsule while settings cover it must not
        // make the two back buttons point to each other.
        let origin = page == .settings ? previous : page
        if origin != .task { beforeCompose = origin.section }
        agent = choice
        page = .task
    }

    func openRecord(_ record: Record) {
        if page != .result { beforeResult = page }
        selected = record.id
        page = .result
    }
    func openHistory() {
        beforeHistory = page == .task ? .task : .tasks
        page = .history
    }
    func settings() {
        if page == .settings { back(); return }
        previous = page
        page = .settings
    }
    func back() {
        switch page {
        case .settings: page = previous
        case .result: page = beforeResult
        case .history: page = beforeHistory
        case .detail: page = .usage
        case .task: page = beforeCompose
        default: page = .overview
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
        guard (includeLocal || claudeEnabled), !testing, !scanning else { return false }
        scanning = true
        defer {
            scanning = false
            now = Date()
            localScanDate = now
        }
        var loaded = false
        if includeLocal {
            do {
                let fresh = try await localMeter.scan()
                localUsage = fresh
                localStatus = fresh.isEmpty ? "无本机用量" : ""
                loaded = true
            } catch {
                localStatus = localUsage.isEmpty ? "本机读取失败" : "上次同步数据"
            }
        }
        if claudeEnabled {
            let meter = claudeMeter
            do {
                let fresh = try await meter.scan()
                if claudeEnabled && meter === claudeMeter {
                    localClaude = fresh
                    claudeStatus = fresh.isEmpty ? "无本机用量" : "已同步 \(fresh.count) 次调用"
                }
            } catch {
                if claudeEnabled && meter === claudeMeter {
                    claudeStatus = localClaude.isEmpty ? "读取失败" : "上次同步数据"
                }
            }
        }
        return loaded
    }

    func refresh(manual:Bool = false) {
        now = Date()
        guard !testing, !refreshing else { return }
        refreshing = true
        refreshTask = Task {
            defer { refreshing = false; refreshed = Date(); now = refreshed }
            async let request = Runner.quota()
            let loaded = await refreshLocal()
            let source = includeLocal ? (loaded ? "已更新本机用量" : localStatus) : (claudeEnabled ? "Claude " + claudeStatus : "已更新工作台用量")
            do {
                quota = try await request
                quotaError = ""
                if manual { flash(source + "，已获取 Codex 额度") }
            } catch {
                quota = nil
                quotaError = error.localizedDescription
                if manual { flash(source + "，未能获取 Codex 额度") }
            }
        }
    }
    @discardableResult private func save() -> Bool {
        guard !testing else { return true }
        guard canSave else { flash("无法写入历史记录，请先检查本地文件。"); return false }
        do { try History.save(records); return true }
        catch { flash("保存失败，\(error.localizedDescription)"); return false }
    }
    private func preparedTask() -> Record? {
        let text = draft.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var record = Record(agent:agent,prompt:text,directory:directory)
        record.model = model(agent)
        return valid(record) ? record : nil
    }

    private func valid(_ record: Record) -> Bool {
        guard available(record.agent) else {
            agent = record.agent
            if page != .settings { settings() }
            flash("请先在设置中连接 \(record.agent.rawValue)")
            return false
        }
        if record.agent != .deepseek {
            var folder:ObjCBool = false
            guard FileManager.default.fileExists(atPath: record.directory,isDirectory:&folder), folder.boolValue else {
                flash("请先选择有效的项目文件夹"); return false
            }
        }
        return true
    }

    // Pending work is an in-memory snapshot. Never import it into usage or run it automatically.
    func requestConfirmation() {
        guard pending == nil else { page = .tasks; flash("请先处理待确认任务"); return }
        guard let request = preparedTask() else { return }
        pending = request
        draft = ""
        page = .tasks
    }

    func reject(_ id: UUID) {
        guard pending?.id == id else { return }
        pending = nil
        flash("已拒绝，任务未发送")
    }

    func approve(_ id: UUID) {
        guard !busy, var request = pending, request.id == id, valid(request) else { return }
        request.date = Date()
        if start(request) { pending = nil }
    }

    func send() {
        guard !busy, let record = preparedTask() else { return }
        if start(record) { draft = "" }
    }

    private func start(_ record: Record) -> Bool {
        let pricing = rates(record.agent)
        now = Date()
        records.insert(record,at:0)
        guard save() else { records.removeFirst(); return false }
        busy = true
        page = .tasks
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
            reportCompletion(result.state, tokens:result.usage?.total)
            job = nil
            save()
            if record.agent == .codex && !Task.isCancelled { refresh() }
        }
        return true
    }
    func stop() { job?.cancel() }
    func shutdown() { stop(); refreshTask?.cancel() }
}
