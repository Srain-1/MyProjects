import Foundation

/// Read-only. The actor retains usage metadata for unchanged files between polls.
actor CodexMeter {
    private struct Stamp: Equatable {
        let size: Int?
        let modified: Date?
    }
    private struct EventKey: Hashable {
        let time: String
        let cumulative, input, cached, output: Int
    }
    private struct FileUsage {
        let stamp: Stamp
        let calls: [(EventKey, Record)]
    }
    private var cache: [URL: FileUsage] = [:]
    private let root: URL
    private let fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions.insert(.withFractionalSeconds)
        return formatter
    }()
    private let whole = ISO8601DateFormatter()

    init(root: URL? = nil) {
        let home = ProcessInfo.processInfo.environment["CODEX_HOME"].flatMap {
            $0.isEmpty ? nil : URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath)
        }
        self.root = root ?? home ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
    }

    func scan() throws -> [Record] {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        var next: [URL: FileUsage] = [:]
        for name in ["sessions", "archived_sessions"] {
            let folder = root.appendingPathComponent(name)
            guard fm.fileExists(atPath: folder.path),
                  try folder.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else { continue }
            var failure: Error?
            guard let files = fm.enumerator(at: folder, includingPropertiesForKeys: Array(keys),
                options: [.skipsHiddenFiles], errorHandler: { _, error in failure = error; return false })
            else { throw CocoaError(.fileReadUnknown) }
            for case let file as URL in files where file.pathExtension == "jsonl" {
                try Task.checkCancellation()
                do {
                    let values = try file.resourceValues(forKeys: keys)
                    guard values.isSymbolicLink != true, values.isRegularFile == true else { continue }
                    let stamp = Stamp(size: values.fileSize, modified: values.contentModificationDate)
                    if let old = cache[file], old.stamp == stamp {
                        next[file] = old
                    } else {
                        next[file] = FileUsage(stamp: stamp, calls: try read(file))
                    }
                } catch CocoaError.fileReadNoSuchFile {
                    continue // The session was archived while enumerating.
                }
            }
            if let failure { throw failure }
        }
        cache = next
        // Forks can contain the original timestamped events under a different session ID.
        var seen = Set<EventKey>()
        var records: [Record] = []
        for file in next.keys.sorted(by: { $0.path < $1.path }) {
            for (key, record) in next[file]!.calls where seen.insert(key).inserted {
                records.append(record)
            }
        }
        return records.sorted { $0.date > $1.date }
    }

    // Read only model, working directory and usage metadata. No message bodies or tool arguments.
    private struct Line: Decodable {
        let timestamp: String?
        let type: String
        let payload: Payload
        struct Payload: Decodable {
            let type, model, cwd: String?
            let info: Info?
        }
        struct Info: Decodable {
            let total_token_usage: Total
            let last_token_usage: Last
        }
        struct Total: Decodable { let total_tokens: Int }
        struct Last: Decodable { let input_tokens, output_tokens: Int; let cached_input_tokens: Int? }
    }

    private func read(_ file: URL) throws -> [(EventKey, Record)] {
        let decoder = JSONDecoder()
        let newline = Data([10])
        let session = Data("\"session_meta\"".utf8)
        let context = Data("\"turn_context\"".utf8)
        let tokens = Data("\"token_count\"".utf8)
        let bytes = try Data(contentsOf: file, options: .uncached)
        var calls: [(EventKey, Record)] = []
        var totals = Set<Int>()
        var model = ""
        var sessionDirectory = ""
        var directory = ""
        func absolutePath(_ value: String) -> String {
            guard value.hasPrefix("/"), !value.utf8.contains(0) else { return "" }
            return URL(fileURLWithPath: value, isDirectory: true).standardizedFileURL.path
        }
        var start = bytes.startIndex
        while start < bytes.endIndex {
            let end = bytes.range(of: newline, in: start..<bytes.endIndex)?.lowerBound ?? bytes.endIndex
            let range = start..<end
            start = end + 1
            guard bytes.range(of: context, in: range) != nil || bytes.range(of: tokens, in: range) != nil
                    || bytes.range(of: session, in: range) != nil,
                  let line = try? decoder.decode(Line.self, from: bytes[range]) else { continue }
            if line.type == "session_meta" {
                sessionDirectory = absolutePath(line.payload.cwd ?? "")
                directory = sessionDirectory
                continue
            }
            if line.type == "turn_context" {
                directory = line.payload.cwd.map(absolutePath) ?? sessionDirectory
                model = line.payload.model ?? ""
                continue
            }
            guard line.type == "event_msg", line.payload.type == "token_count",
                  let info = line.payload.info, let time = line.timestamp,
                  let date = fractional.date(from: time) ?? whole.date(from: time) else { continue }
            let last = info.last_token_usage
            let total = info.total_token_usage.total_tokens
            // Cached input and reasoning output are already included in their respective counts.
            let usage = Usage(input: last.input_tokens, output: last.output_tokens, cached: last.cached_input_tokens ?? 0)
            guard usage.input >= 0, usage.output >= 0, usage.input <= Int.max - usage.output,
                  (0...usage.input).contains(usage.cached), usage.total > 0,
                  total > 0, totals.insert(total).inserted else { continue }
            let key = EventKey(time: time, cumulative: total, input: usage.input, cached: usage.cached, output: usage.output)
            let record = Record(agent: .codex, prompt: "", directory: directory, date: date, state: .success,
                                usage: usage, cost: CodexPricing.estimate(usage, model: model), model: model)
            calls.append((key, record))
        }
        return calls
    }
}
