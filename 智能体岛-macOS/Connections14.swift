import Foundation

// Keep only usage metadata. The user's conversation bodies are never decoded or stored.
actor ClaudeMeter14 {
    private struct Entry: Decodable {
        let type: String
        let timestamp: String
        let cwd: String?
        let message: Message
        struct Message: Decodable {
            let id: String
            let model: String
            let usage: Counts
        }
        struct Counts: Decodable {
            let input_tokens, output_tokens: Int
            let cache_creation_input_tokens, cache_read_input_tokens: Int?
        }
    }
    private struct Cached {
        let size: Int
        let modified: Date
        let rows: [String: Record]
    }
    private let root: URL
    private var cache = [URL: Cached]()
    private let fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions.insert(.withFractionalSeconds)
        return formatter
    }()
    private let seconds = ISO8601DateFormatter()
    init(root: URL? = nil) {
        let config = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"]
        let home = FileManager.default.homeDirectoryForCurrentUser
        let folder = config.flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath:$0) : nil } ?? home.appendingPathComponent(".claude")
        self.root = root ?? folder.appendingPathComponent("projects")
    }

    // Streaming emits several copies of the same message, and forks may replay it.
    private func insert(_ record: Record, key: String, into rows: inout [String:Record]) {
        if let old = rows[key], (old.usage?.total ?? 0) >= (record.usage?.total ?? 0) { return }
        rows[key] = record
    }

    private func read(_ url: URL) throws -> [String:Record] {
        var rows = [String:Record]()
        let decoder = JSONDecoder()
        let bytes = try Data(contentsOf:url, options:.uncached)
        let newline = Data([10])
        let marker = Data("\"usage\"".utf8)
        var start = bytes.startIndex
        while start < bytes.endIndex {
            try Task.checkCancellation()
            let end = bytes.range(of:newline,in:start..<bytes.endIndex)?.lowerBound ?? bytes.endIndex
            let range = start..<end
            start = end + 1
            guard bytes.range(of:marker,in:range) != nil,
                  let event = try? decoder.decode(Entry.self,from:bytes[range]),
                  event.type == "assistant", !event.message.id.isEmpty, event.message.model != "<synthetic>",
                  let date = fractional.date(from:event.timestamp) ?? seconds.date(from:event.timestamp) else { continue }
            let counts = event.message.usage
            let read = counts.cache_read_input_tokens ?? 0
            let written = counts.cache_creation_input_tokens ?? 0
            guard [counts.input_tokens,counts.output_tokens,read,written].allSatisfy({ (0...Int(Int32.max)).contains($0) }) else { continue }
            let usage = Usage(input:counts.input_tokens + read + written,output:counts.output_tokens,cached:read)
            guard usage.total > 0 else { continue }
            let cwd = event.cwd ?? ""
            let path = cwd.hasPrefix("/") && !cwd.utf8.contains(0) ? URL(fileURLWithPath:cwd,isDirectory:true).standardizedFileURL.path : ""
            let row = Record(agent:.claude,prompt:"",directory:path,date:date,state:.success,usage:usage,model:event.message.model)
            insert(row,key:event.message.id,into:&rows)
        }
        return rows
    }

    func scan() throws -> [Record] {
        let fm = FileManager.default
        guard fm.fileExists(atPath:root.path),
              try root.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink != true else {
            cache.removeAll()
            return []
        }
        let keys: Set<URLResourceKey> = [.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey,.contentModificationDateKey]
        var failure: Error?
        guard let files = fm.enumerator(at:root,includingPropertiesForKeys:Array(keys),
                                       options:.skipsHiddenFiles,errorHandler:{ _,error in failure = error; return false }) else {
            throw CocoaError(.fileReadUnknown)
        }
        var next = [URL:Cached]()
        var rows = [String:Record]()
        for case let file as URL in files where file.pathExtension == "jsonl" {
            try Task.checkCancellation()
            do {
                let values = try file.resourceValues(forKeys:keys)
                guard values.isRegularFile == true, values.isSymbolicLink != true,
                      let size = values.fileSize, let modified = values.contentModificationDate else { continue }
                let entry: Cached
                if let hit = cache[file], hit.size == size, hit.modified == modified { entry = hit }
                else { entry = Cached(size:size,modified:modified,rows:try read(file)) }
                next[file] = entry
                for (key,row) in entry.rows { insert(row,key:key,into:&rows) }
            } catch CocoaError.fileReadNoSuchFile { continue }
        }
        if let failure { throw failure }
        cache = next
        return rows.values.sorted { $0.date > $1.date }
    }
}

enum Probe14 {
    static func validModels(_ data: Data, status: Int) -> Bool {
        struct Response: Decodable {
            struct Model: Decodable { let id: String }
            let object: String
            let data: [Model]
        }
        guard status == 200, let result = try? JSONDecoder().decode(Response.self,from:data) else { return false }
        return result.object == "list" && result.data.contains { !$0.id.isEmpty }
    }
}

#if !CONNECTION_TEST
import SwiftUI

struct Connections14: View {
    @ObservedObject var store: Store
    @State private var results: [Provider:String] = [:]
    @State private var probing: Provider?
    @State private var checking: Task<Void,Never>?

    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            Text("智能体连接").font(.headline)
            ForEach(Provider.allCases) { provider in
                HStack(spacing:9) {
                    AgentMark(agent:provider).frame(width:22,height:22)
                    Text(provider.rawValue).fontWeight(.medium)
                    Spacer()
                    Text(probing == provider ? "正在检测…" : results[provider] ?? status(provider))
                        .foregroundStyle(.secondary).font(.callout).lineLimit(1).minimumScaleFactor(0.8)
                    Button(provider == .deepseek ? "测试密钥" : "检测") { check(provider) }
                        .buttonStyle(.bordered).controlSize(.small)
                        .disabled(probing != nil)
                        .help(provider == .deepseek ? "使用钥匙串中已保存的密钥读取模型列表，不发送对话" : "检查本机客户端")
                }
            }
            Divider()
            Toggle(isOn:$store.claudeEnabled) {
                HStack {
                    Text("统计本机 Claude Code 用量")
                    if store.claudeEnabled { Text(store.claudeStatus).font(.caption).foregroundStyle(.secondary) }
                }
            }.toggleStyle(.switch).tint(.green)
            Text("仅在本机汇总 Claude 项目日志中的模型、目录和 Token 等元数据。日志缺少可靠单价，费用显示为未知。DeepSeek 测试仅读取模型列表。")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.padding(15).islandCard()
            .onDisappear { checking?.cancel(); probing = nil }
    }

    private func status(_ p:Provider) -> String {
        if p == .codex && (store.weekly != nil || store.fiveHour != nil) { return "已获取账户额度" }
        if p == .deepseek { return store.available(p) ? "已保存密钥" : "尚未配置密钥" }
        return store.available(p) ? "已安装 · 登录待验证" : "未检测到命令"
    }

    private func check(_ p:Provider) {
        guard !store.testing else { return }
        probing = p
        checking = Task {
            let result = await Self.probe(p)
            guard !Task.isCancelled else { return }
            results[p] = result
            probing = nil
        }
    }

    nonisolated private static func probe(_ p:Provider) async -> String {
        do {
            if p == .deepseek {
                guard Runner.hasKey() else { return "请先保存密钥" }
                let (data,code) = try await Runner.deepSeekModels()
                if code == 401 || code == 403 { return "密钥或权限无效" }
                return Probe14.validModels(data,status:code) ? "已读取模型列表" : "无法读取模型列表（\(code)）"
            }
            guard let path = Runner.path(p) else { return "未检测到命令" }
            switch p {
            case .codex:
                _ = try await Runner.quota()
                return "已连接 · 额度可用"
            case .claude:
                struct Auth: Decodable { let loggedIn: Bool }
                let data = try await Runner.run(path,args:["auth","status"],input:"",directory:"",timeout:12)
                let auth = try JSONDecoder().decode(Auth.self,from:data)
                return auth.loggedIn ? "已登录" : "未登录"
            case .agy: return "已安装 · 登录需调用验证"
            case .deepseek: return "检测失败"
            }
        } catch {
            return p == .deepseek ? "请检查网络或钥匙串" : "已安装 · 无法确认登录"
        }
    }
}
#endif
