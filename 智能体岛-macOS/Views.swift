import SwiftUI

struct IslandCard: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        content
            .background {
                shape.fill(Color(red:0.018,green:0.018,blue:0.038).opacity(0.68))
                    .overlay(shape.fill(.white.opacity(0.078)))
                    .overlay(shape.strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.31), .white.opacity(0.10), .white.opacity(0.23)],
                                       startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
            }
    }
}

extension View {
    func islandCard() -> some View { modifier(IslandCard()) }
}

private let islandGreen = Color(red: 0.04, green: 0.91, blue: 0.12)

private func periodTitle(_ days: Int) -> String {
    days == 1 ? "今天" : "近 \(days) 天"
}

private struct PeriodMenu: View {
    @Binding var days: Int
    var compact = false
    var body: some View {
        Menu {
            Picker("时间范围", selection: $days) {
                ForEach([1, 7, 30, 365], id: \.self) { day in
                    Text(periodTitle(day)).tag(day)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(periodTitle(days))
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .font(.system(size: compact ? 11 : 12, weight: .medium))
        .fixedSize()
        .padding(.horizontal, compact ? 0 : 8)
        .frame(height: 25)
        .background(.white.opacity(compact ? 0 : 0.055), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(compact ? 0 : 0.23)).allowsHitTesting(false))
        .help("切换统计时间范围")
    }
}

private struct Metric: View {
    let title: String
    let value: String
    var size: CGFloat = 25
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: size < 23 ? 11 : 12.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.84))
            Text(value)
                .font(.system(size: size, weight: .semibold))
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.60)
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(value == "—" ? "部分记录缺少用量或单价，无法汇总" : title + " " + value)
    }
}

private struct MetricsCard: View {
    let summary: Summary
    var agent: Provider?
    var source = "工作台用量"
    @Binding var days: Int
    var body: some View {
        let size: CGFloat = agent == nil ? 26 : 23
        VStack(spacing: 10) {
            HStack(spacing: 5) {
                Text(agent.map { $0.rawValue + " ·" } ?? source)
                    .font(.system(size: 14, weight: .semibold))
                if agent == nil { Spacer() }
                PeriodMenu(days: $days, compact: agent != nil)
                if agent != nil { Spacer() }
            }
            HStack(spacing: 22) {
                Metric(title: "调用次数", value: summary.count.formatted(), size: size)
                Divider()
                Metric(title: "Token 总量", value: summary.tokenLabel(), size: size)
                Divider()
                Metric(title: "估算费用", value: summary.costLabel, size: size)
            }
            .frame(height: 47)
        }
        .padding(.horizontal, 17)
        .frame(height: 112)
        .islandCard()
    }
}

struct DashboardContent: View {
    @ObservedObject var store: Store
    var body: some View {
        Group {
            switch store.page {
            case .overview:
                let records = store.usageRecords.filter { $0.agent == store.agent }
                VStack(spacing: 10) {
                    OverviewQuota(store: store, today: Summary(records, days: 1, now: store.now))
                    ActivityCard(records: records, now: store.now)
                    TaskSummary(store: store)
                }
            case .usage:
                VStack(spacing: 10) {
                    MetricsCard(summary: Summary(store.usageRecords, days: store.days, now: store.now), source: store.includeLocal ? "本机与工作台用量" : "工作台用量", days: $store.days)
                    AgentTable(store: store)
                    ActivityCard(records: store.usageRecords, now: store.now)
                }
            case .detail:
                let records = store.usageRecords.filter { $0.agent == store.agent }
                VStack(spacing: 11) {
                    AgentDetail(store: store, summary: Summary(records, days: store.days, now: store.now))
                    CostCard(records: records, now: store.now, days: $store.days)
                    ActivityCard(records: records, now: store.now)
                }
            case .task:
                let records = store.usageRecords.filter { $0.agent == store.agent }
                VStack(spacing: 11) {
                    Composer(store: store)
                    MetricsCard(summary: Summary(records, days: store.days, now: store.now),
                                agent: store.agent, days: $store.days)
                    RecentTasks(store: store, records: store.records.filter { $0.agent == store.agent }.sorted { $0.date > $1.date })
                }
            default: EmptyView()
            }
        }
        .foregroundStyle(.white)
        .buttonStyle(.plain)
        .frame(width: 556, height: 530)
    }
}

private struct Meter: View {
    let fraction: Double
    var body: some View {
        GeometryReader { geometry in
            Capsule().fill(.white.opacity(0.20))
                .overlay(alignment: .leading) {
                    Capsule().fill(islandGreen)
                        .frame(width: geometry.size.width * min(1, max(0, fraction)))
                }
        }
    }
}

private struct AgentTable: View {
    @ObservedObject var store: Store
    var body: some View {
        let summaries = Provider.allCases.map { agent in
            Summary(store.usageRecords.filter { $0.agent == agent }, days: store.days, now: store.now)
        }
        let maximum = Double(max(1, summaries.compactMap(\.knownUsage?.total).max() ?? 0))
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("智能体").frame(width: 138, alignment: .leading)
                Text("调用次数").frame(width: 80, alignment: .leading)
                Text("Token").frame(width: 146, alignment: .leading)
                Text("估算费用")
                Spacer()
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.85))
            .frame(height: 32)
            ForEach(Provider.allCases.indices, id: \.self) { index in
                let agent = Provider.allCases[index]
                let usage = summaries[index]
                Divider()
                HStack(spacing: 0) {
                    HStack(spacing: 9) {
                        AgentMark(agent: agent).frame(width: 23, height: 23)
                        Text(agent.rawValue)
                    }
                    .frame(width: 138, alignment: .leading)
                    Text(usage.count.formatted()).frame(width: 80, alignment: .leading)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(usage.tokenLabel())
                        Meter(fraction: Double(usage.knownUsage?.total ?? 0) / maximum)
                            .frame(width: 114, height: 5)
                    }
                    .frame(width: 146, alignment: .leading)
                    Text(usage.costLabel)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button { store.compose(agent) } label: {
                        HStack(spacing: 3) {
                            Text("新任务")
                            Image(systemName: "arrow.up.right")
                        }
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(width: 54, height: 38, alignment: .trailing)
                        .contentShape(Rectangle())
                    }
                    .help("使用 \(agent.rawValue) 新建任务")
                }
                .font(.system(size: 13.5, weight: .medium))
                .lineLimit(1).minimumScaleFactor(0.65)
                .frame(height: 41)
                .help("≥ 表示只合计已知用量或费用，— 表示缺少数据")
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .frame(height: 210)
        .islandCard()
    }
}

private extension QuotaWindow {
    func countdown(from now: Date) -> String {
        let minutes = Int(ceil(reset.timeIntervalSince(now) / 60))
        if minutes >= 1440 { return "\(minutes / 1440) 天 \(minutes / 60 % 24) 小时后重置" }
        if minutes < 60 { return "\(minutes) 分后重置" }
        return "\(minutes / 60) 小时 \(minutes % 60) 分后重置"
    }
}

private struct OverviewQuota: View {
    @ObservedObject var store: Store
    let today: Summary
    private var connected: Bool { store.weekly != nil || store.fiveHour != nil }

    var body: some View {
        VStack(alignment:.leading,spacing:11) {
            HStack {
                Text(store.agent.rawValue + (store.agent == .codex ? " 额度" : " 工作台"))
                    .font(.system(size:16,weight:.semibold))
                Spacer()
                if store.agent == .codex {
                    Circle().fill(connected ? islandGreen : .orange).frame(width:7,height:7)
                    Text(connected ? "已连接" : store.refreshing ? "连接中" : "未获取额度")
                        .font(.system(size:13)).help(store.quotaError)
                } else {
                    Button("连接设置", action:store.settings).font(.callout)
                }
            }
            if store.agent == .codex {
                HStack(spacing:21) {
                    column("5 小时额度",store.fiveHour)
                    Divider()
                    column("每周额度",store.weekly)
                }.frame(height:106).padding(.horizontal,4)
            } else {
                VStack(alignment:.leading,spacing:12) {
                    Text("今日 Token 分布").foregroundStyle(.secondary)
                    HStack {
                        Metric(title:"输入",value:today.tokenLabel(\.input),size:20)
                        Metric(title:"输出",value:today.tokenLabel(\.output),size:20)
                        Metric(title:"缓存读取",value:today.tokenLabel(\.cached),size:20)
                    }
                    Text("仅统计从工作台发送的任务，未接入账户额度。").font(.caption).foregroundStyle(.secondary)
                }.frame(height:106)
            }
            Divider()
            HStack(spacing:20) {
                Metric(title:"今日调用",value:today.count.formatted() + " 次")
                Divider()
                Metric(title:"今日 Token",value:today.tokenLabel())
                Divider()
                Metric(title:"估算费用",value:today.costLabel)
            }.frame(height:54).padding(.horizontal,6)
            .help(store.agent == .codex ? store.localLabel + " · 美元估算值，非账单" : "仅工作台 · 美元估算值，非账单")
        }.padding(.horizontal,16).frame(height:247).islandCard()
    }

    private func column(_ title:String,_ window:QuotaWindow?) -> some View {
        VStack(alignment:.leading,spacing:8) {
            Text(title)
            HStack(alignment:.firstTextBaseline,spacing:9) {
                Text(window.map { "\($0.remaining)%" } ?? "—")
                    .font(.system(size:30,weight:.semibold)).monospacedDigit()
                Text("剩余").font(.system(size:13))
            }
            Meter(fraction:Double(window?.remaining ?? 0)/100).frame(height:11)
            Text(window?.countdown(from:store.now) ?? (store.refreshing ? "读取中…" : "暂无数据"))
                .font(.system(size:13)).foregroundStyle(.white.opacity(0.86))
        }.help(window?.reset.formatted() ?? store.quotaError)
    }
}

private struct AgentDetail: View {
    @ObservedObject var store: Store
    let summary: Summary

    private var quota: QuotaWindow? { store.agent == .codex ? store.weekly : nil }
    private var reset: String { quota?.countdown(from: store.now) ?? "暂无数据" }

    var body: some View {
        HStack(spacing: 11) {
            VStack(spacing: 11) {
                HStack {
                    Text("每周额度")
                    Spacer()
                    Text(reset)
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(quota.map { "\($0.remaining)%" } ?? "—")
                        .font(.system(size: 23, weight: .semibold))
                    Text("剩余")
                    Spacer()
                    Text(quota.map { "已使用 \(100 - $0.remaining)%" } ?? "未获取账户额度")
                }
                Meter(fraction: Double(quota?.remaining ?? 0) / 100).frame(height: 8)
                Divider().padding(.vertical, 2)
                HStack(spacing: 11) {
                    Metric(title: periodTitle(store.days) + "调用", value: summary.count.formatted() + " 次", size: 22)
                    Divider()
                    Metric(title: "输入 Token", value: summary.tokenLabel(\.input), size: 22)
                    Divider()
                    Metric(title: "输出 Token", value: summary.tokenLabel(\.output), size: 22)
                }
                .frame(height: 50)
            }
            .padding(.horizontal, 16)
            .frame(maxHeight: .infinity)
            .islandCard()
            VStack(alignment: .leading, spacing: 9) {
                Text("当前智能体")
                Text(store.agent.rawValue).font(.system(size: 19, weight: .semibold))
                Spacer()
                if store.agent == .codex {
                    Menu {
                        Button("本机 + 工作台") { store.includeLocal = true }
                        Button("仅工作台") { store.includeLocal = false }
                    } label: {
                        Text(store.localLabel)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("本机统计含 Codex 已归档会话，每条新增用量计一次模型调用。切换后同时更新总览。")
                } else { Text("工作台用量") }
                Spacer()
                Button { store.compose(store.agent) } label: {
                    HStack {
                        Text("新建任务")
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(.white.opacity(0.95), in: RoundedRectangle(cornerRadius: 9))
                }
            }
            .padding(.horizontal, 13).padding(.vertical, 16)
            .frame(width: 182)
            .islandCard()
        }
        .font(.system(size: 11.5, weight: .medium))
        .frame(height: 182)
    }
}

private struct CostCard: View {
    let records: [Record]
    let now: Date
    @Binding var days: Int

    private func costBar(date: Date, cost: Double?, peak: Double) -> some View {
        let ratio = (cost ?? 0) / peak
        let height = CGFloat(max(4.0, ratio * 64.0))
        let value = cost == nil ? "缺少用量或单价" : money(cost)
        let title = date.formatted(date: .abbreviated, time: .omitted) + "  " + value
        return RoundedRectangle(cornerRadius: 2)
            .fill(Color.white.opacity(0.18 + ratio * 0.7))
            .frame(width: 8, height: height)
            .overlay { if cost == nil { Text("?").offset(y: -10) } }
            .frame(height: 70, alignment: .bottom)
            .contentShape(Rectangle())
            .help(title)
    }

    var body: some View {
        let summary = Summary(records, days: days, now: now)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let groups = Dictionary(grouping: summary.items) { calendar.startOfDay(for: $0.date) }
        let peak = max(0.000001, groups.values.map { $0.compactMap(\.cost).reduce(0, +) }.max() ?? 0)
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 9) {
                Text("成本估算").help("本机 Codex 按模型的标准 API 单价折算，含缓存折扣，不代表订阅实际扣费。")
                Text(summary.costLabel).font(.system(size: 19, weight: .semibold))
                PeriodMenu(days: $days, compact: true)
            }
            .frame(width: 122, alignment: .leading)
            if summary.count == 0 {
                Text("暂无调用记录").foregroundStyle(.secondary).frame(maxWidth: .infinity)
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .bottom, spacing: 4) {
                        ForEach((1 - days)...0, id: \.self) { offset in
                            let date = calendar.date(byAdding: .day, value: offset, to: today)!
                            let cost = Summary(groups[date] ?? [], days: days, now: now).knownCost
                            costBar(date: date, cost: cost, peak: peak)
                        }
                    }
                    .padding(.bottom, 10)
                }
                .defaultScrollAnchor(.trailing)
            }
            VStack(alignment: .trailing, spacing: 11) {
                Text("最近一天")
                Text(Summary(records, days: 1, now: now).costLabel)
                    .font(.system(size: 19, weight: .semibold))
                Text(summary.cost == nil ? "缺少用量或单价" : "估算值 · 非账单")
            }
            .frame(width: 122, alignment: .trailing)
        }
        .font(.system(size: 11.5, weight: .medium))
        .lineLimit(1).minimumScaleFactor(0.65)
        .padding(.horizontal, 16)
        .frame(height: 124)
        .islandCard()
    }
}

private enum ActivityMode: String, CaseIterable {
    case daily = "每天", weekly = "每周", cumulative = "累计"
}

private struct Bucket: Identifiable {
    let id: Date
    let tokens: Int?
    let label: String
}

private struct ActivityCard: View {
    let records: [Record]
    let now: Date
    @State private var mode = ActivityMode.daily
    private let calendar = Calendar.current

    // Keep the heatmap on a rolling year even when the summary uses a shorter period.
    private var columns: [[Bucket]] {
        let today = calendar.startOfDay(for: now)
        let first = calendar.date(byAdding: .day, value: -364, to: today)!
        let grouped = Dictionary(grouping: records.filter { $0.date >= first && $0.date <= now }) {
            calendar.startOfDay(for: $0.date)
        }
        let start = calendar.dateInterval(of: .weekOfYear, for: first)!.start
        var result: [[Bucket]] = []
        var running: Int? = 0
        var week = start
        while week <= today {
            var cells: [Bucket] = []
            var total: Int? = 0
            for index in 0..<7 {
                let day = calendar.date(byAdding: .day, value: index, to: week)!
                guard day <= today else { break }
                let entries = grouped[day] ?? []
                let values = entries.compactMap(\.usage?.total)
                let daily: Int? = entries.isEmpty || !values.isEmpty ? values.reduce(0,+) : nil
                total = total.flatMap { sum in daily.map { sum + $0 } }
                running = running.flatMap { sum in daily.map { sum + $0 } }
                let count = mode == .cumulative ? running : daily
                let title = day.formatted(date: .abbreviated, time: .omitted)
                cells.append(Bucket(id: day, tokens: count, label: title + (mode == .cumulative ? " 累计" : "")))
            }
            if mode == .weekly, let end = cells.last?.id {
                let range = max(first, week).formatted(date: .abbreviated, time: .omitted)
                    + " – " + end.formatted(date: .abbreviated, time: .omitted)
                cells = [Bucket(id: week, tokens: total, label: range)]
            }
            result.append(cells)
            week = calendar.date(byAdding: .day, value: 7, to: week)!
        }
        return result
    }

    var body: some View {
        let start = calendar.date(byAdding: .day, value: -364, to: calendar.startOfDay(for: now))!
        let matrix = columns
        let peak = Double(max(1, matrix.flatMap { $0 }.compactMap(\.tokens).max() ?? 0))
        VStack(spacing: 14) {
            HStack(spacing: 6) {
                Text("Token 活动").font(.system(size: 15, weight: .semibold))
                Spacer()
                ForEach(ActivityMode.allCases, id: \.self) { choice in
                    Button { mode = choice } label: {
                        Text(choice.rawValue)
                            .font(.system(size: 11, weight: .medium))
                            .frame(width: 40, height: 23)
                            .background(.white.opacity(choice == mode ? 0.30 : 0.04), in: Capsule())
                            .overlay(Capsule().strokeBorder(.white.opacity(choice == mode ? 0.36 : 0.15)))
                    }
                }
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 3) {
                    ForEach(matrix.indices, id: \.self) { index in
                        let column = matrix[index]
                        VStack(spacing: 3) {
                            ForEach(column) { bucket in
                                if bucket.id < start && mode != .weekly {
                                    Color.clear.frame(width: 11, height: 11)
                                } else {
                                    cell(bucket, peak: peak)
                                }
                            }
                        }
                        .frame(height: 95, alignment: .top)
                        .overlay(alignment: .topLeading) {
                            if let date = column.first?.id, calendar.component(.day, from: date) <= 7 {
                                Text("\(calendar.component(.month, from: date))月")
                                    .font(.system(size: 10, weight: .medium))
                                    .fixedSize().offset(y: 103)
                            }
                        }
                    }
                }
                .padding(.bottom, 30)
                .padding(.trailing, 10)
            }
            .defaultScrollAnchor(.trailing)
            .frame(height: 125)
        }
        .padding(.horizontal, 16)
        .frame(maxHeight: .infinity)
        .islandCard()
    }

    private func cell(_ bucket: Bucket, peak: Double) -> some View {
        let ratio = Double(bucket.tokens ?? 0) / peak
        let blue = Color(red: 0.05 + 0.34 * ratio, green: 0.56 + 0.22 * ratio, blue: 1)
        let description = bucket.label + "  " + (bucket.tokens.map { $0.formatted() + " Token" } ?? "用量未知")
        return RoundedRectangle(cornerRadius: 2)
            .fill(ratio > 0 ? blue.opacity(0.28 + sqrt(ratio) * 0.72) : .white.opacity(0.055))
            .frame(width: mode == .weekly ? 14 : 11, height: mode == .weekly ? 95 : 11)
            .overlay { if bucket.tokens == nil { Text("?").font(.system(size: 9)) } }
            .help(description)
            .accessibilityLabel(description)
    }
}

private struct Composer: View {
    @ObservedObject var store: Store
    @FocusState private var editing: Bool
    @State private var connected = false

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .topLeading) {
                if store.draft.isEmpty {
                    Text("描述要交给 \(store.agent.rawValue) 的任务…")
                        .padding(.leading, 5).foregroundStyle(.white.opacity(0.5))
                }
                TextEditor(text: $store.draft)
                    .scrollContentBackground(.hidden)
                    .focused($editing)
                    .accessibilityLabel("任务内容")
            }
            .font(.system(size: 15))
            HStack(spacing: 10) {
                if store.agent == .deepseek {
                    Label("仅发送文本", systemImage: "text.bubble")
                } else {
                    Button(action: store.pickFolder) {
                        HStack(spacing: 7) {
                            Image(systemName: "folder")
                            Text(URL(fileURLWithPath: store.directory).lastPathComponent)
                                .lineLimit(1).truncationMode(.middle)
                            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                        }
                    }
                    .help(store.directory)
                }
                Spacer()
                if connected {
                    Button(action: store.requestConfirmation) {
                        Label("稍后确认", systemImage: "clock")
                    }
                    .disabled(store.draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || store.pending != nil)
                    .help("暂存一个待确认任务，授权后才会发送")
                }
                if store.busy {
                    Button(action: store.stop) { Label("停止当前任务", systemImage: "stop.fill") }
                        .foregroundStyle(.red)
                } else if !connected {
                    Button(action: store.settings) {
                        Label("连接 \(store.agent.rawValue)", systemImage: "gearshape")
                    }
                } else {
                    let ready = !store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    Button(action: store.send) {
                        HStack(spacing: 6) {
                            Text("发送")
                            Image(systemName: "arrow.up")
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(width: 73, height: 32)
                        .background(.white.opacity(ready ? 1 : 0.48), in: Capsule())
                    }
                    .disabled(!ready)
                    .keyboardShortcut(.return, modifiers: .command)
                    .help("发送任务 ⌘↩")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .font(.system(size: 14, weight: .medium))
            .frame(height: 32)
            .padding(.leading, 5)
        }
        .padding(.horizontal, 12)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(height: 203)
        .background(Color(red: 0.3, green: 0.3, blue: 0.46).opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        .islandCard()
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(editing ? 0.25 : 0)))
        .onChange(of: store.agent, initial: true) {
            connected = store.available(store.agent)
            editing = true
        }
        .onChange(of: store.refreshed) { connected = store.available(store.agent) }
    }
}

private struct RecentTasks: View {
    @ObservedObject var store: Store
    let records: [Record]

    private func stamp(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: store.now) {
            return date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
        }
        if calendar.isDateInYesterday(date) { return "昨天" }
        return date.formatted(.dateTime.month(.twoDigits).day(.twoDigits))
    }

    @ViewBuilder private func stateIcon(_ state: Record.State) -> some View {
        switch state {
        case .success: Image(systemName: "checkmark.circle").foregroundStyle(islandGreen)
        case .failure: Image(systemName: "xmark.circle").foregroundStyle(.red)
        case .running: ProgressView().controlSize(.small)
        case .stopped: Image(systemName: "stop.circle").foregroundStyle(.secondary)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Button(action: store.openHistory) {
                Text("工作台最近任务").font(.system(size: 15, weight: .semibold))
            }
            .help("查看全部历史记录")
            if records.isEmpty {
                Text("从这里发送的任务会显示在此处")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(records) { record in
                            if record.id != records.first?.id { Divider() }
                            Button { store.openRecord(record) } label: {
                                HStack(spacing: 14) {
                                    stateIcon(record.state)
                                        .font(.system(size: 16, weight: .bold))
                                        .frame(width: 20).accessibilityLabel(record.state.rawValue)
                                    Text(record.prompt).lineLimit(1).truncationMode(.tail)
                                    Spacer()
                                    Text(stamp(record.date)).foregroundStyle(.white.opacity(0.8)).fixedSize()
                                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                                }
                                .font(.system(size: 14, weight: .medium))
                                .frame(height: 41)
                                .contentShape(Rectangle())
                            }
                            .help(record.state.rawValue + " · " + String(record.prompt.prefix(100)))
                        }
                    }
                }
            }
        }
        .padding(17)
        .frame(maxHeight: .infinity)
        .islandCard()
    }
}
