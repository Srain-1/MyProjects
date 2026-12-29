import Foundation

@main struct MeterTests {
    static func main() async throws {
        if CommandLine.arguments.contains("--live") {
            do {
                let rows = try await CodexMeter().scan()
                print("calls=\(rows.count) tokens=\(rows.compactMap(\.usage?.total).reduce(0,+)) estimatedUSD=\(rows.compactMap(\.cost).reduce(0,+)) assigned=\(rows.filter { !$0.directory.isEmpty }.count) projects=\(Set(rows.map(\.directory).filter { !$0.isEmpty }).count) unpriced=\(rows.filter { $0.cost == nil }.count) errors=0")
            } catch { print("errors=1"); exit(1) }
            return
        }

        let fm = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: home) }
        let meter = CodexMeter(root: home)
        let empty = try await meter.scan()
        precondition(empty.isEmpty)
        let file = home.appendingPathComponent("sessions/2026/12/01/example.jsonl")
        let copy = home.appendingPathComponent("archived_sessions/copy.jsonl")
        for url in [file, copy] {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        func event(_ date: String, _ total: Int, cached: Int = 80) -> String {
            """
            {"timestamp":"2026-12-01T00:00:\(date)Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":\(total)},"last_token_usage":{"input_tokens":100,"cached_input_tokens":\(cached),"output_tokens":10,"reasoning_output_tokens":6,"total_tokens":110}}}}
            """
        }
        let context = #"{"type":"turn_context","payload":{"model":"gpt-6.2-sol"}}"#
        let first = event("01.012", 110)
        let second = event("02", 220)
        let lines = [
            #"{"type":"response_item","payload":{"type":"message","text":"token_count"}}"#,
            #"{"type":"event_msg","payload":{"type":"token_count","info":null}}"#,
            context, "invalid", first, event("01.089",110), event("01.099", 160, cached: 120),
            #"{"type":"turn_context","payload":{"model":"unknown"}}"#
        ].joined(separator:"\n") + "\n"
        try Data((lines + second.dropLast()).utf8).write(to:file)
        try Data((context + "\n" + first).utf8).write(to:copy)
        let ignored = home.appendingPathComponent("other.jsonl")
        try Data(event("05", 800).utf8).write(to:ignored)
        try fm.createSymbolicLink(at: file.deletingLastPathComponent().appendingPathComponent("link.jsonl"), withDestinationURL: ignored)
        let once = try await meter.scan()
        precondition(once.count == 1)
        let record = once[0]
        precondition(record.agent == .codex && record.state == .success)
        precondition(record.prompt.isEmpty && record.reply.isEmpty && record.directory.isEmpty)
        precondition(record.model == "gpt-6.2-sol" && record.usage?.total == 110 && record.usage?.cached == 80)
        precondition(abs((record.cost ?? 0) - 0.000148) < 1e-10)
        let unchanged = try await meter.scan()
        precondition(unchanged.map(\.id) == once.map(\.id))

        try Data((lines + second).utf8).write(to:file)
        try Data((context + "\n" + first + "\n" + event("03",220)).utf8)
            .write(to:copy.deletingLastPathComponent().appendingPathComponent("fork.jsonl"))
        let rows = try await meter.scan().sorted { $0.date < $1.date }
        precondition(rows.count == 3 && rows[1].model == "unknown" && rows[1].cost == nil)
        precondition(abs(rows[1].date.timeIntervalSince(rows[0].date) - 0.988) < 0.001)
        try fm.removeItem(at: file)
        let remaining = try await meter.scan()
        precondition(remaining.count == 2)
        let turns = [
            #"{"type":"session_meta","payload":{"cwd":"/work/default"}}"#,
            context, event("04",110),
            #"{"type":"turn_context","payload":{"cwd":"/work/项目 A/","model":"gpt-6.2-sol"}}"#,
            event("05",220),
            #"{"type":"turn_context","payload":{"cwd":"relative","model":"unknown"}}"#,
            event("06",330),
            context, event("07",440)
        ]
        try Data(turns.joined(separator:"\n").utf8).write(to:file)
        let paths = try await meter.scan().sorted { $0.date < $1.date }.suffix(4)
        guard paths.map(\.directory) == ["/work/default","/work/项目 A","","/work/default"] else {
            print("FAIL · session fallback, per-turn paths, invalid directory")
            exit(1)
        }
        precondition(paths.allSatisfy { $0.prompt.isEmpty && $0.reply.isEmpty })
        print("PASS · 会话目录、逐轮目录切换、无效目录与本地对话隔离")
        print("PASS · Codex usage, cache, forks, archives, partial writes, pricing")
    }
}
