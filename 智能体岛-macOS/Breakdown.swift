import SwiftUI

enum Breakdown: String, CaseIterable {
    case provider = "智能体", model = "模型", project = "项目"
}

struct UsageGroup: Identifiable {
    let id: String
    let title: String
    let caption: String
    let provider: Provider?
    let count: Int
    let tokens: Int?
    let tokenText: String
    let costText: String

    static func rows(_ records: [Record], by mode: Breakdown) -> [Self] {
        let grouped = Dictionary(grouping: records) { record -> String in
            switch mode {
            case .provider: return record.agent.rawValue
            case .model: return record.agent.rawValue + "/" + record.model
            case .project:
                // Text-only requests never use the directory saved in a draft.
                return record.agent == .deepseek ? "" : record.directory
            }
        }
        let keys = mode == .provider ? Provider.allCases.map(\.rawValue) : Array(grouped.keys)
        let result = keys.map { key -> Self in
            let items = grouped[key] ?? []
            let title: String
            let caption: String
            var provider: Provider?
            switch mode {
            case .provider:
                title = key
                caption = ""
                provider = Provider(rawValue:key)
            case .model:
                let name = items.first?.model ?? ""
                title = name.isEmpty ? "默认模型" : name
                provider = items.first?.agent
                caption = provider?.rawValue ?? ""
            case .project:
                title = key.isEmpty ? "未归属" : URL(fileURLWithPath:key).lastPathComponent
                caption = key.isEmpty ? "无项目路径或仅发送文本" : key
            }
            let summary = Summary(items:items)
            return Self(id:key, title:title, caption:caption, provider:provider, count:items.count,
                        tokens:summary.knownUsage?.total, tokenText:summary.tokenLabel(), costText:summary.costLabel)
        }
        if mode == .provider { return result }
        return result.sorted {
            let lhs = $0.tokens ?? -1, rhs = $1.tokens ?? -1
            return lhs != rhs ? lhs > rhs : $0.id < $1.id
        }
    }
}

struct UsageBreakdown: View {
    @ObservedObject var store: Store
    let summary: Summary
    @State private var mode: Breakdown = .provider

    var body: some View {
        let rows = UsageGroup.rows(summary.items, by:mode)
        let maximum = Double(max(1, rows.compactMap(\.tokens).max() ?? 0))
        VStack(spacing:0) {
            HStack(spacing:4) {
                ForEach(Breakdown.allCases, id:\.self) { item in
                    Button { mode = item } label: {
                        Text(item.rawValue).font(.system(size:12,weight:.medium))
                            .frame(width:55,height:24)
                            .background { if item == mode { Color.clear.modifier(Chip(selected:true)) } }
                            .contentShape(Capsule())
                    }.accessibilityAddTraits(item == mode ? .isSelected : [])
                }
                Spacer()
                Text("调用次数").frame(width:66,alignment:.trailing)
                Text("Token" + (mode == .provider ? "" : " ↓")).frame(width:116,alignment:.trailing)
                Text("估算费用").frame(width:110,alignment:.trailing)
                Color.clear.frame(width:28)
            }.font(.system(size:12)).foregroundStyle(.white.opacity(0.9)).frame(height:39)
            Divider()
            if rows.isEmpty {
                Text("这段时间暂无调用记录").foregroundStyle(.secondary).frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing:0) {
                        ForEach(rows) { row in
                            if row.id != rows.first?.id { Divider() }
                            line(row, maximum:maximum)
                        }
                    }
                }.id(mode)
            }
        }.padding(.horizontal,16).padding(.bottom,5).frame(height:221).islandCard()
    }

    private func line(_ row: UsageGroup, maximum:Double) -> some View {
        HStack(spacing:4) {
            HStack(spacing:9) {
                if let agent = row.provider {
                    AgentMark(agent:agent).frame(width:21,height:21)
                } else {
                    Image(systemName:row.id.isEmpty ? "tray" : "folder.fill")
                        .foregroundStyle(row.id.isEmpty ? Color.secondary : .cyan).frame(width:21)
                }
                VStack(alignment:.leading,spacing:2) {
                    Text(row.title).lineLimit(1).truncationMode(.middle)
                    if !row.caption.isEmpty {
                        Text(row.caption).font(.system(size:10.5)).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
            }.frame(maxWidth:.infinity,alignment:.leading).help(row.caption.isEmpty ? row.title : row.caption)
            Text(row.count.formatted()).frame(width:66,alignment:.trailing)
            VStack(alignment:.trailing,spacing:4) {
                Text(row.tokenText)
                Capsule().fill(.white.opacity(0.10)).frame(width:88,height:3)
                    .overlay(alignment:.leading) {
                        Capsule().fill(.cyan.opacity(0.85)).frame(width:88 * Double(row.tokens ?? 0)/maximum)
                    }
            }.frame(width:116,alignment:.trailing)
            Text(row.costText).frame(width:110,alignment:.trailing)
            if let agent = row.provider, mode == .provider {
                Button { store.compose(agent) } label: {
                    Image(systemName:"square.and.pencil").frame(width:28,height:28)
                }.help("使用 \(agent.rawValue) 新建任务").accessibilityLabel("使用 \(agent.rawValue) 新建任务")
            } else if mode == .project && !row.id.isEmpty {
                Button { store.openStudio(row.id) } label: {
                    Image(systemName:"arrow.up.right.square").frame(width:28,height:28)
                }.help("查看项目用量分析").accessibilityLabel("查看项目用量分析")
            } else {
                Color.clear.frame(width:28)
            }
        }.font(.system(size:13.5,weight:.medium)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.65).frame(height:43)
    }
}
