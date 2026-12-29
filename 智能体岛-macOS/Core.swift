import Foundation

enum Provider: String, Codable, CaseIterable, Identifiable {
    case codex = "Codex", claude = "Claude Code", agy = "Antigravity", deepseek = "DeepSeek"
    var id: String { rawValue }
    var command: String {
        switch self {
        case .codex: return "codex"
        case .claude: return "claude"
        case .agy: return "agy"
        case .deepseek: return ""
        }
    }
}

struct Rates: Codable {
    var input: Double?
    var cached: Double?
    var output: Double?
}

struct Usage: Codable {
    let input: Int
    let output: Int
    var cached = 0
    var total: Int { input + output }
    func cost(_ rates: Rates) -> Double? {
        guard let i = rates.input, let o = rates.output,
              input >= 0, output >= 0, (0...input).contains(cached),
              cached == 0 || rates.cached != nil else { return nil }
        return (Double(input - cached)*i + Double(cached)*(rates.cached ?? i) + Double(output)*o)/1_000_000
    }
}

struct Record: Codable, Identifiable {
    enum State: String, Codable {
        case running = "执行中", success = "已完成", failure = "失败", stopped = "已停止"
    }
    var id = UUID()
    let agent: Provider
    let prompt: String
    let directory: String
    var date = Date()
    var state = State.running
    var reply = ""
    var usage: Usage?
    var cost: Double?
    var model = ""
}

struct Summary {
    let items: [Record]
    var count: Int { items.count }
    var knownUsage: Usage? {
        let values = items.compactMap(\.usage)
        guard !values.isEmpty || items.isEmpty else { return nil }
        return values.reduce(Usage(input:0,output:0)) { a,b in
            Usage(input:a.input+b.input,output:a.output+b.output,cached:a.cached+b.cached)
        }
    }
    var knownCost: Double? {
        let costs = items.compactMap(\.cost)
        return costs.isEmpty && !items.isEmpty ? nil : costs.reduce(0,+)
    }
    var tokens: Int? { total(\.total) }
    var cost: Double? {
        items.allSatisfy { $0.cost != nil } ? items.compactMap(\.cost).reduce(0,+) : nil
    }
    func total(_ key: KeyPath<Usage, Int>) -> Int? {
        items.allSatisfy { $0.usage != nil } ? items.compactMap { $0.usage?[keyPath: key] }.reduce(0,+) : nil
    }
    init(items: [Record]) { self.items = items }
    init(_ records: [Record], days: Int, now: Date = Date()) {
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: 1 - days, to: cal.startOfDay(for: now))!
        items = records.filter { $0.date >= start && $0.date <= now }
    }
}

enum History {
    static let file = FileManager.default.urls(for:.applicationSupportDirectory, in:.userDomainMask)[0]
        .appendingPathComponent("AgentIsland/history.json")
    static func load(_ url: URL = file) throws -> [Record] {
        guard FileManager.default.fileExists(atPath:url.path) else { return [] }
        var records = try JSONDecoder().decode([Record].self, from: Data(contentsOf:url))
        for index in records.indices where records[index].state == .running {
            records[index].state = .stopped
            records[index].reply += (records[index].reply.isEmpty ? "" : "\n") + "上次退出时任务未完成。请检查后手动重试。"
        }
        return records
    }
    static func save(_ records: [Record], to url: URL = file) throws {
        let fm = FileManager.default
        let folder = url.deletingLastPathComponent()
        if !fm.fileExists(atPath:folder.path) {
            try fm.createDirectory(at:folder, withIntermediateDirectories:true, attributes:[.posixPermissions:0o700])
        }
        try JSONEncoder().encode(records).write(to:url,options:.atomic)
        try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
    }
}

// Standard API equivalent, USD per million tokens. This is not a ChatGPT charge.
// https://developers.openai.com/api/docs/pricing/ (2026-12-26)
enum CodexPricing {
    static func estimate(_ usage: Usage, model: String) -> Double? {
        let base: (Double,Double,Double)
        switch model {
        case "gpt-6.3-astra", "gpt-6.2-astra": base = (8, 0.40, 40)
        case "gpt-6.2-sol": base = (2, 0.10, 10)
        case "gpt-6.1-terra": base = (1, 0.05, 7.50)
        case "gpt-6-luna": base = (0.10, 0.01, 0.75)
        default: return nil
        }
        let long = usage.input > 272_000
        return usage.cost(Rates(input:base.0 * (long ? 2 : 1),
                                cached:base.1 * (long ? 2 : 1),
                                output:base.2 * (long ? 1.5 : 1)))
    }
}
