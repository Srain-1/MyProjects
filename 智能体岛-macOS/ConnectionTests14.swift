import Foundation

@main struct ConnectionTests14 {
    static func main() async throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at:base) }
        let root = base.appendingPathComponent("projects")
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        let file = root.appendingPathComponent("session.jsonl")
        let meter = ClaudeMeter14(root: root)
        func log(_ id: String, output: Int, cwd: String = "/work/一") -> String {
            """
            {"type":"assistant","timestamp":"2026-01-04T09:00:01.200Z","cwd":"\(cwd)","requestId":"req-\(id)","message":{"id":"\(id)","content":[{"text":"private"}],"model":"sample","usage":{"input_tokens":2,"output_tokens":\(output),"cache_read_input_tokens":3,"cache_creation_input_tokens":4}}}
            """
        }
        let initial = [log("a",output:2),log("a",output:9),log("b",output:-2),"{",log("x",output:12).replacingOccurrences(of:"assistant",with:"user")]
        try Data(initial.joined(separator:"\n").utf8).write(to:file)
        try Data(log("a",output:2).utf8).write(to:root.appendingPathComponent("copy.jsonl"))
        let outside = base.appendingPathComponent("outside.jsonl")
        try Data(log("outside",output:12).utf8).write(to:outside)
        try fm.createSymbolicLink(at:root.appendingPathComponent("link.jsonl"),withDestinationURL:outside)
        let calls = try await meter.scan()
        precondition(calls.count == 1 && calls.first?.directory == "/work/一")
        let row = calls[0]
        precondition(row.model == "sample" && row.prompt.isEmpty && row.reply.isEmpty && row.cost == nil)
        precondition(row.usage?.total == 18 && row.usage?.cached == 3)
        try Data(log("c",output:5,cwd:"relative").utf8).write(to:file)
        let updated = try await meter.scan()
        precondition(updated.count == 2 && updated.filter { $0.directory.isEmpty }.count == 1)
        try fm.removeItem(at:root)
        let removed = try await meter.scan()
        precondition(removed.isEmpty)
        let command = try Runner.command(Record(agent:.claude,prompt:"test",directory:"/tmp"))
        precondition(command.args.contains("--no-session-persistence"))
        let payload = Data(#"{"object":"list","data":[{"id":"deepseek-demo"}]}"#.utf8)
        precondition(Probe14.validModels(payload,status:200))
        precondition(!Probe14.validModels(payload,status:401))
        precondition(!Probe14.validModels(Data("{}".utf8),status:200))
        print("PASS · Claude 日志去重、缓存读写、路径和隐私、临时任务隔离、DeepSeek 模型响应")
    }
}
