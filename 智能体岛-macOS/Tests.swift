import Foundation
@main struct Tests {
 static func main() async throws {
    let now = Date(), start = Calendar.current.startOfDay(for: now)
    let rates = Rates(input: 2, cached: 0.5, output: 10)
    let tokens = Usage(input: 1000, output: 200, cached: 500)
    precondition(abs(tokens.cost(rates)! - 0.00325) < 1e-8)
    precondition(tokens.cost(Rates()) == nil)
    var a = Record(agent: .codex, prompt: "一", directory: "/tmp")
    a.date = start; a.usage = tokens; a.cost = tokens.cost(rates); a.state = .success
    var b = Record(agent: .claude, prompt: "二", directory: "/tmp")
    b.date = start.addingTimeInterval(-1)
    var c = b; c.date = now.addingTimeInterval(120)
    let s = Summary([a,b,c], days: 1, now: now)
    precondition(s.count == 1 && s.tokens == 1200 && s.cost == a.cost)
    let partial = Summary([a,b], days: 7, now: now)
    precondition(partial.count == 2 && partial.cost == nil && partial.tokens == nil)
    precondition(partial.knownUsage?.total == 1200 && partial.knownCost == a.cost)
    precondition(Summary([b],days:7,now:now).knownUsage == nil)
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:file) }
    try History.save([a,b], to:file)
    let restored = try History.load(file)
    precondition(restored.last?.state == .stopped && restored.first?.state == .success)
    print("PASS · 计费、缺失值、日期和中断恢复")
    try await services()
 }
}

extension Tests {
    static func services() async throws {
        let rates = Rates(input: 2, cached: 0.5, output: 10)
        func parse(_ agent: Provider, _ text: String) throws -> Record {
            try Runner.parse(Record(agent: agent, prompt: "测试", directory: "/tmp"),
                             output: Data(text.utf8), rates: rates)
        }

        let codex = try parse(.codex, """
        {"type":"item.completed","item":{"type":"agent_message","text":"整理中"}}
        {"type":"item.completed","item":{"type":"agent_message","text":"结果"}}
        {"type":"turn.completed","usage":{"input_tokens":1000,"cached_input_tokens":500,"output_tokens":200}}
        """)
        precondition(codex.reply == "结果" && codex.state == .success)
        precondition(codex.usage?.total == 1200 && codex.cost == 0.00325)
        let claude = try parse(.claude, #"{"result":"回答","usage":{"input_tokens":50,"output_tokens":20,"cache_creation_input_tokens":30,"cache_read_input_tokens":40},"total_cost_usd":0.4}"#)
        precondition(claude.usage?.total == 140 && claude.usage?.cached == 40 && claude.cost == 0.4)
        let agy = try parse(.agy, #"{"response":"回答","usage":{"input_tokens":100,"output_tokens":8,"cache_read_tokens":50}}"#)
        precondition(agy.usage?.cached == 50 && agy.usage?.output == 8)
        let streamed = try parse(.agy, """
        {"event":"init","init":{}}
        {"event":"result","result":{"status":"SUCCESS","response":"回答","usage":{"input_tokens":100,"output_tokens":8,"cache_read_tokens":50}}}
        """)
        precondition(streamed.reply == "回答" && streamed.usage?.total == 108)
        let deepseek = try parse(.deepseek, #"{"model":"test","choices":[{"message":{"content":"你好"}}],"usage":{"prompt_tokens":120,"completion_tokens":15,"prompt_cache_hit_tokens":110}}"#)
        precondition(deepseek.reply == "你好" && deepseek.model == "test")
        precondition(deepseek.usage?.cached == 110 && deepseek.usage?.total == 135)
        let partial = try parse(.agy, #"{"response":"正常"}"#)
        precondition(partial.usage == nil && partial.cost == nil)
        let invalidCount = try parse(.agy, #"{"response":"正常","usage":{"input_tokens":true,"output_tokens":8}}"#)
        precondition(invalidCount.usage == nil && invalidCount.cost == nil)
        for (agent, text) in [(Provider.claude, #"{"is_error":true,"result":"拒绝"}"#),
                              (.codex, #"{"type":"turn.failed"}"#), (.agy, "{}"), (.deepseek, "invalid")] {
            precondition((try? parse(agent, text)) == nil)
        }

        let window = #"{"id":2,"result":{"rateLimits":{"secondary":{"usedPercent":32,"windowDurationMins":10080,"resetsAt":1800000000}}}}"#
        let now = Date(timeIntervalSince1970: 1799900000)
        let quota = try Runner.parseQuota(Data(window.utf8), now: now)
        precondition(quota.fiveHour == nil && quota.weekly?.remaining == 68 && quota.weekly?.reset.timeIntervalSince1970 == 1800000000)
        let short = window.replacingOccurrences(of: "10080", with: "300")
        let single = try Runner.parseQuota(Data(short.utf8), now: now)
        precondition(single.fiveHour?.remaining == 68 && single.weekly == nil)
        let both = #"{"result":{"rateLimits":{"secondary":{"usedPercent":95,"windowDurationMins":300,"resetsAt":1799900100},"primary":{"usedPercent":13,"windowDurationMins":10080,"resetsAt":1800000000}}}}"#
        let windows = try Runner.parseQuota(Data(both.utf8), now: now)
        precondition(windows.fiveHour?.remaining == 5 && windows.weekly?.remaining == 87)
        let expired = try Runner.parseQuota(Data(both.utf8), now: now.addingTimeInterval(100))
        precondition(expired.fiveHour == nil && expired.weekly?.remaining == 87)
        for invalid in ["true", "-1", "101", "1.5"] {
            let malformed = both.replacingOccurrences(of: "95", with: invalid)
            let valid = try Runner.parseQuota(Data(malformed.utf8), now: now)
            precondition(valid.fiveHour == nil && valid.weekly != nil)
        }
        print("PASS · 5 小时和每周额度独立解析、校验与过期")
        precondition((try? Runner.parseQuota(Data(window.utf8), now: quota.weekly!.reset)) == nil)
        let alternate = #"{"id":2,"result":{"rateLimitsByLimitId":{"codex":{"primary":{"usedPercent":15,"windowDurationMins":10080,"resetsAt":1800000000}}}}}"#
        let primary = try Runner.parseQuota(Data(alternate.utf8), now: now)
        precondition(primary.weekly?.remaining == 85)

        let sensitive = "/usage\n秘密\""
        for provider in [Provider.claude, .agy, .codex] {
            let record = Record(agent: provider, prompt: sensitive, directory: "/tmp")
            let command = try Runner.command(record)
            precondition(!command.args.contains(where: { $0.contains("秘密") }))
            if provider == .agy {
                let body = try JSONSerialization.jsonObject(with: Data(command.input.utf8)) as? [String: Any]
                let message = body?["message"] as? [String: String]
                precondition(message?["content"] == sensitive && command.args.contains("--mode=plan"))
            } else {
                precondition(command.input == sensitive)
            }
            if provider == .claude {
                precondition(command.args.contains("--strict-mcp-config") && command.args.contains("Read,Glob,Grep"))
            }
        }

        let payload = String(repeating: "中文\n", count: 40000)
        let missing = try? await Runner.run("/usr/bin/false", args: [], input: "", directory: "/tmp", timeout: 1)
        precondition(missing == nil)
        let empty = Record(agent: .codex, prompt: "   ", directory: "/tmp")
        let skipped = try? await Runner.execute(empty, rates: rates)
        precondition(skipped == nil)
        let echoed = try await Runner.run("/bin/cat", args: [], input: payload, directory: "/tmp", timeout: 5)
        precondition(echoed == Data(payload.utf8))
        let start = Date()
        let task = Task { try await Runner.run("/bin/sleep", args: ["15"], input: "", directory: "/tmp", timeout: 10) }
        try await Task.sleep(nanoseconds: 100_000_000)
        task.cancel()
        do { _ = try await task.value; preconditionFailure("取消未生效") } catch is CancellationError {}
        do {
            _ = try await Runner.run("/bin/sleep", args: ["15"], input: "", directory: "/tmp", timeout: 0.1)
            preconditionFailure("未超时")
        } catch { precondition(error.localizedDescription.contains("超时")) }
        precondition(Date().timeIntervalSince(start) < 4)
        let childPID = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: childPID) }
        let script = #"(trap '' TERM; exec /bin/sleep 3) & echo $! > "$1"; wait"#
        _ = try? await Runner.run("/bin/sh", args: ["-c", script, "sh", childPID.path], input: "",
                                 directory: "/tmp", timeout: 0.25)
        let pid = Int32(try String(contentsOf: childPID, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines))!
        try await Task.sleep(for: .milliseconds(750))
        precondition(kill(pid, 0) != 0 && errno == ESRCH)
        let truncated = try parse(.deepseek, #"{"choices":[{"finish_reason":"length","message":{"content":"未完"}}],"usage":{"prompt_tokens":12,"completion_tokens":3}}"#)
        precondition(truncated.state == .failure && truncated.reply.contains("未完") && truncated.usage?.total == 15)
        print("PASS · 四种回复、配额、用量、错误与子进程取消和超时")
        if CommandLine.arguments.contains("--quota") {
            let real = try await Runner.quota()
            print("PASS · Codex 实时窗口 · 5 小时 \(real.fiveHour != nil) · 每周 \(real.weekly != nil)")
        }
    }
}
