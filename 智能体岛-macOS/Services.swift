import Foundation
import Security

struct Quota {
    var fiveHour: QuotaWindow?
    var weekly: QuotaWindow?
}

struct QuotaWindow {
    let remaining: Int
    let reset: Date
}

private struct ServiceError: LocalizedError {
    var errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

enum Runner {
    private typealias Object = [String: Any]
    private static let home = FileManager.default.homeDirectoryForCurrentUser.path
    private static let searchPaths = [
        "\(home)/.local/bin", "\(home)/.npm-global/bin", "\(home)/.antigravity/bin",
        "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin",
        "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS"
    ] + (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":")
        .map(String.init).filter { $0.hasPrefix("/") }

    static func path(_ agent: Provider) -> String? {
        guard !agent.command.isEmpty else { return nil }
        return searchPaths.map { $0 + "/" + agent.command }.first {
            var directory: ObjCBool = false
            let fm = FileManager.default
            return fm.fileExists(atPath: $0, isDirectory: &directory)
                && !directory.boolValue && fm.isExecutableFile(atPath: $0)
        }
    }

    static func available(_ agent: Provider) -> Bool {
        agent == .deepseek ? hasKey() : path(agent) != nil
    }

    static func quota() async throws -> Quota {
        guard let cli = path(.codex) else { throw ServiceError("请安装 Codex 并登录。") }
        let requests = """
        {"id":1,"method":"initialize","params":{"clientInfo":{"name":"agent_island","version":"1.0"}}}
        {"method":"initialized"}
        {"id":2,"method":"account/rateLimits/read","params":{}}

        """
        let data = try await run(cli, args: ["app-server", "--stdio"], input: requests,
                                 directory: home, timeout: 20, responseID: 2)
        return try parseQuota(data)
    }

    private static func object(_ data: Data) -> Object? {
        try? JSONSerialization.jsonObject(with: data) as? Object
    }

    // JSONSerialization bridges booleans as NSNumber too. A true flag is not one token.
    private static func number(_ value: Any?) -> NSNumber? {
        guard let numeric = value as? NSNumber, CFGetTypeID(numeric) != CFBooleanGetTypeID() else { return nil }
        return numeric
    }

    static func parseQuota(_ data: Data, now: Date = Date()) throws -> Quota {
        let result = object(data)?["result"] as? Object
        let indexed = result?["rateLimitsByLimitId"] as? [String: Object]
        var quota = Quota()
        for limits in [indexed?["codex"], result?["rateLimits"] as? Object] {
            if let name = limits?["limitId"] as? String, name != "codex" { continue }
            for key in ["primary", "secondary"] {
                guard let window = limits?[key] as? Object,
                      let duration = window["windowDurationMins"] as? Int,
                      let used = number(window["usedPercent"]) as? Int, (0...100).contains(used),
                      let reset = number(window["resetsAt"]) as? Double,
                      reset > now.timeIntervalSince1970, reset < Date.distantFuture.timeIntervalSince1970 else { continue }
                let value = QuotaWindow(remaining: 100 - used, reset: Date(timeIntervalSince1970: reset))
                if duration == 300, quota.fiveHour == nil { quota.fiveHour = value }
                if duration == 10080, quota.weekly == nil { quota.weekly = value }
            }
        }
        guard quota.fiveHour != nil || quota.weekly != nil else {
            throw ServiceError("未获取到 Codex 额度，请检查登录状态和账户方案。")
        }
        return quota
    }

    static func command(_ request: Record) throws -> (args: [String], input: String) {
        let model = request.model.isEmpty ? [] : ["--model", request.model]
        switch request.agent {
        case .codex:
            return (["exec", "--json", "--skip-git-repo-check", "--sandbox", "read-only", "--ephemeral",
                     "--ignore-user-config", "--disable", "apps", "--disable", "hooks", "--disable", "plugins",
                     "--no-subagents"] + model + ["-"], request.prompt)
        case .claude:
            return (["-p", "--output-format", "json", "--safe-mode", "--strict-mcp-config",
                     "--disallowedTools", "mcp__*", "--tools", "Read,Glob,Grep", "--disable-slash-commands",
                     "--permission-mode", "dontAsk", "--no-session-persistence"] + model, request.prompt)
        case .agy:
            let message: Object = ["event": "user", "message": ["content": request.prompt]]
            let data = try JSONSerialization.data(withJSONObject: message)
            return (["--mode=plan", "--sandbox", "--disable-slash-commands", "--input-format", "stream-json",
                     "--output-format", "stream-json"] + model, String(decoding: data, as: UTF8.self) + "\n")
        case .deepseek: throw ServiceError("DeepSeek 需要使用接口调用。")
        }
    }

    static func execute(_ record: Record, rates: Rates) async throws -> Record {
        try Task.checkCancellation()
        var request = record
        request.model = request.model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !record.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ServiceError("请输入任务内容。")
        }
        let output: Data
        if request.agent == .deepseek {
            if request.model.isEmpty { request.model = "deepseek-flash" }
            output = try await completion(request)
        } else {
            guard let cli = path(request.agent) else {
                throw ServiceError("找不到 \(request.agent.command)，请先安装并登录。")
            }
            let invocation = try command(request)
            output = try await run(cli, args: invocation.args, input: invocation.input,
                                   directory: request.directory, timeout: 600)
        }
        try Task.checkCancellation()
        return try parse(request, output: output, rates: rates)
    }

    private static func usage(_ info: Object?, agent: Provider) -> Usage? {
        guard let info else { return nil }
        let key: String
        switch agent {
        case .codex: key = "cached_input_tokens"
        case .claude: key = "cache_read_input_tokens"
        case .agy: key = "cache_read_tokens"
        case .deepseek: key = "prompt_cache_hit_tokens"
        }
        guard let cached = number(info[key] ?? 0) as? Int,
              let created = number(info["cache_creation_input_tokens"] ?? 0) as? Int,
              let raw = number(info[agent == .deepseek ? "prompt_tokens" : "input_tokens"]) as? Int,
              let output = number(info[agent == .deepseek ? "completion_tokens" : "output_tokens"]) as? Int,
              [raw, output, cached, created].allSatisfy({ (0...Int(Int32.max)).contains($0) }) else { return nil }
        // Claude reports uncached prompt tokens separately from cache reads and writes.
        let input = raw + (agent == .claude ? cached + created : 0)
        return cached <= input ? Usage(input: input, output: output, cached: cached) : nil
    }

    static func parse(_ request: Record, output: Data, rates: Rates) throws -> Record {
        let invalid = ServiceError("\(request.agent.rawValue) 未返回有效结果，请检查登录状态、模型和权限。")
        var result = request
        var reply: String?
        var payload = Object()
        result.state = .success
        if request.agent == .codex {
            for line in output.split(separator: 10) {
                guard let event = object(Data(line)) else { continue }
                switch event["type"] as? String {
                case "item.completed":
                    if let item = event["item"] as? Object, item["type"] as? String == "agent_message" {
                        reply = item["text"] as? String
                    }
                case "turn.completed": payload = event
                case "turn.failed": throw invalid
                default: continue
                }
            }
            guard !payload.isEmpty else { throw invalid }
        } else {
            if request.agent == .agy {
                for line in output.split(separator: 10) {
                    guard let event = object(Data(line)) else { continue }
                    if event["event"] as? String == "result", let result = event["result"] as? Object {
                        payload = result
                    } else if event["response"] != nil {
                        payload = event
                    }
                }
            } else if let json = object(output) {
                payload = json
            }
            let json = payload
            guard json["is_error"] as? Bool != true, json["status"] as? String != "ERROR" else { throw invalid }
            switch request.agent {
            case .claude: reply = json["result"] as? String
            case .agy: reply = json["response"] as? String
            case .deepseek:
                let choice = (json["choices"] as? [Object])?.first
                let message = choice?["message"] as? Object
                reply = message?["content"] as? String
                if let reason = choice?["finish_reason"] as? String, reason != "stop" {
                    result.state = .failure
                    reply = "DeepSeek 未完成回复（\(reason)）。\n" + (reply ?? "")
                }
            case .codex: throw invalid
            }
        }
        guard let reply, !reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw invalid }
        result.reply = reply
        result.model = payload["model"] as? String ?? request.model
        result.usage = usage(payload["usage"] as? Object, agent: request.agent)
        result.cost = result.usage?.cost(rates)
        if request.agent == .claude, let billed = number(payload["total_cost_usd"]) as? Double, billed >= 0 {
            result.cost = billed
        }
        return result
    }
}

extension Runner {
    // Nonblocking pipes let us drain large replies while feeding stdin, with cancellation
    // checks even if the CLI stalls. RPC calls require stdin open until the matching reply.
    static func run(_ cli: String, args: [String], input: String, directory: String,
                    timeout: TimeInterval, responseID: Int? = nil) async throws -> Data {
        let child = Process(), stdin = Pipe(), stdout = Pipe()
        child.executableURL = URL(fileURLWithPath: cli)
        child.arguments = args
        child.currentDirectoryURL = URL(fileURLWithPath: directory.isEmpty ? home : directory)
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = searchPaths.joined(separator: ":")
        child.environment = environment
        child.standardInput = stdin
        child.standardOutput = stdout
        child.standardError = FileHandle.nullDevice
        let reader = stdout.fileHandleForReading, writer = stdin.fileHandleForWriting
        let source = reader.fileDescriptor, sink = writer.fileDescriptor
        let ioError = ServiceError("无法与命令行工具通信。")
        guard fcntl(source, F_SETFL, O_NONBLOCK) != -1,
              fcntl(sink, F_SETFL, O_NONBLOCK) != -1,
              fcntl(sink, F_SETNOSIGPIPE, 1) != -1 else { throw ioError }
        try Task.checkCancellation()
        do { try child.run() }
        catch { throw ServiceError("启动失败，请检查命令及工作目录。") }
        let pid = child.processIdentifier
        let target = getpgid(pid) == pid ? -pid : pid
        defer {
            try? writer.close()
            try? reader.close()
            // Descendants may ignore TERM and outlive the group leader.
            if (target < 0 || child.isRunning) && kill(target, SIGTERM) == 0 {
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
                    if target < 0 || child.isRunning { kill(target, SIGKILL) }
                }
            }
        }
        return try await withTaskCancellationHandler {
            try await exchange(child, writer: writer, source: source, input: input,
                               timeout: timeout, responseID: responseID)
        } onCancel: {
            // shutdown() may immediately exit the app, before the next suspension returns.
            if target < 0 || child.isRunning { kill(target, SIGKILL) }
        }
    }

    private static func exchange(_ child: Process, writer: FileHandle, source: Int32, input: String,
                                 timeout: TimeInterval, responseID: Int?) async throws -> Data {
        let sink = writer.fileDescriptor
        let ioError = ServiceError("无法与命令行工具通信。")
        let deadline = ContinuousClock.now + .seconds(timeout)
        let bytes = Array(input.utf8)
        var sent = 0, buffer = [UInt8](repeating: 0, count: 65536), data = Data()
        var inputClosed = false
        while true {
            try Task.checkCancellation()
            if ContinuousClock.now >= deadline { throw ServiceError("请求超时，已停止等待。") }
            if sent < bytes.count {
                let written = bytes.withUnsafeBytes {
                    Darwin.write(sink, $0.baseAddress!.advanced(by: sent), min(4096, bytes.count - sent))
                }
                if written > 0 { sent += written }
                else if written < 0 && errno != EAGAIN && errno != EINTR { throw ioError }
            }
            if sent == bytes.count && !inputClosed && responseID == nil {
                try? writer.close()
                inputClosed = true
            }
            let count = Darwin.read(source, &buffer, buffer.count)
            if count > 0 {
                data.append(contentsOf: buffer.prefix(count))
                guard data.count <= 32 * 1024 * 1024 else { throw ServiceError("返回内容过大。") }
                if let responseID {
                    while let end = data.firstIndex(of: 10) {
                        let line = Data(data[..<end])
                        if object(line)?["id"] as? Int == responseID { return line }
                        data.removeSubrange(...end)
                    }
                }
                continue
            }
            if count < 0 && errno != EAGAIN && errno != EINTR { throw ioError }
            if count == 0 && !child.isRunning {
                try Task.checkCancellation()
                guard child.terminationStatus == 0, responseID == nil else {
                    throw ServiceError("命令执行失败（\(child.terminationStatus)），请检查登录状态、模型和工作目录。")
                }
                return data
            }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

extension Runner {
    private static var keyQuery: Object {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "AgentIsland.DeepSeek", kSecAttrAccount as String: "APIKey"]
    }

    static func hasKey() -> Bool {
        SecItemCopyMatching(keyQuery as CFDictionary, nil) == errSecSuccess
    }

    static func saveKey(_ key: String) throws {
        let value = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.utf8.allSatisfy({ (33...126).contains($0) }) else {
            throw ServiceError("请输入有效的 DeepSeek API 密钥。")
        }
        let attributes = [kSecValueData as String: Data(value.utf8)]
        var status = SecItemUpdate(keyQuery as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var insert = keyQuery
            insert[kSecValueData as String] = Data(value.utf8)
            status = SecItemAdd(insert as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw ServiceError("无法保存密钥，请检查钥匙串权限。") }
    }

    private static func authorization() throws -> String {
        var query = keyQuery
        query[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data, let key = String(data: data, encoding: .utf8), !key.isEmpty else {
            throw ServiceError("请在设置中保存 DeepSeek API 密钥并允许访问钥匙串。")
        }
        return "Bearer " + key
    }

    // Explicit connection check. Do not follow redirects or send a prompt.
    static func deepSeekModels() async throws -> (Data, Int) {
        var request = URLRequest(url: URL(string: "https://api.deepseek.com/models")!)
        request.setValue(try authorization(), forHTTPHeaderField: "Authorization")
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 15
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: request, delegate: NoRedirect())
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    private static func completion(_ record: Record) async throws -> Data {
        var request = URLRequest(url: URL(string: "https://api.deepseek.com/chat/completions")!)
        request.httpMethod = "POST"
        request.setValue(try authorization(), forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": record.model, "messages": [["role": "user", "content": record.prompt]]
        ] as Object)
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 120
        config.timeoutIntervalForResource = 600
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        try Task.checkCancellation()
        let answer: (Data, URLResponse)
        do { answer = try await session.data(for: request, delegate: NoRedirect()) }
        catch {
            try Task.checkCancellation()
            throw ServiceError("DeepSeek 请求失败，请检查网络连接。")
        }
        let status = (answer.1 as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw ServiceError("DeepSeek 请求失败（HTTP \(status)），请检查密钥、模型及账户余额。")
        }
        return answer.0
    }
}
