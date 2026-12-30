import Foundation

struct Budget14 {
    let summary: Summary
    let forecast: Double?
    let warning: String?
    init(records:[Record], now:Date, limit:Double, threshold:Int = 80) {
        let cal = Calendar.current
        let rows = Analysis14.month(records,containing:now,now:now)
        summary = Summary(items:rows)
        let spent = summary.knownCost ?? 0
        if limit > 0 && spent >= limit {
            warning = "本月估算费用已达预算"
        } else if limit > 0 && spent >= limit * Double(threshold) / 100 {
            warning = "本月预算已用 \(threshold)% 以上"
        } else {
            warning = nil
        }
        // Extrapolate the observed daily rate, excluding the incomplete current day.
        let today = cal.startOfDay(for:now)
        let prior = Summary(items:rows.filter { $0.date < today })
        if let first = prior.items.map(\.date).min(), summary.cost != nil, let total = prior.cost,
           let elapsed = cal.dateComponents([.day],from:cal.startOfDay(for:first),to:today).day, elapsed >= 3,
           let end = cal.dateInterval(of:.month,for:now)?.end,
           let left = cal.dateComponents([.day],from:today,to:end).day {
            forecast = max(spent, total + total / Double(elapsed) * Double(left))
        } else { forecast = nil }
    }
}

enum Analysis14 {
    static func month(_ records:[Record],containing date:Date,now:Date) -> [Record] {
        guard let interval = Calendar.current.dateInterval(of:.month,for:date) else { return [] }
        return records.filter { $0.date >= interval.start && $0.date < interval.end && $0.date <= now }
    }
    static func hours(_ records:[Record]) -> [Int] {
        let cal = Calendar.current
        var counts = Array(repeating:0,count:24)
        for item in records { counts[cal.component(.hour,from:item.date)] += 1 }
        return counts
    }
    static func project(_ row:Record) -> String {
        row.agent == .deepseek ? "" : row.directory
    }
    static func name(_ path:String) -> String {
        path.isEmpty ? "未归属" : URL(fileURLWithPath:path,isDirectory:true).lastPathComponent
    }
    static func csv(_ records:[Record]) -> String {
        func quote(_ value:String) -> String {
            let clean = value.components(separatedBy:.controlCharacters).joined(separator:" ").trimmingCharacters(in:.whitespacesAndNewlines)
            let safe = clean.first.map { "=+-@＝＋－＠".contains($0) } == true ? "'" + clean : clean
            return "\"" + safe.replacingOccurrences(of:"\"",with:"\"\"") + "\""
        }
        let date = ISO8601DateFormatter()
        date.timeZone = .current
        var lines = ["\u{feff}时间,智能体,模型,项目名称,状态,输入Token,缓存读取Token,输出Token,总Token,估算费用USD"]
        for r in records.sorted(by: { $0.date < $1.date }) {
            let texts = [date.string(from:r.date),r.agent.rawValue,r.model,name(project(r)),r.state.rawValue]
            let counts = [r.usage?.input,r.usage?.cached,r.usage?.output,r.usage?.total].map { $0.map(String.init) ?? "" }
            lines.append((texts.map(quote) + counts + [r.cost.map { String($0) } ?? ""]).joined(separator:","))
        }
        return lines.joined(separator:"\r\n")
    }
}

#if !ANALYTICS_TEST
import SwiftUI
import UniformTypeIdentifiers

@MainActor struct Studio14: View {
    @ObservedObject var store: Store
    @State private var days = 7
    @State private var monthly = false
    @State private var month: Date?
    @State private var edit = false
    @State private var amount = ""
    @State private var invalid = false
    @State private var error = ""
    private var path: String? { store.studioProject }

    var body: some View {
        let all = store.usageRecords.filter { $0.date <= store.now }
        let scoped = path.map { key in all.filter { Analysis14.project($0) == key } } ?? all
        let date = month ?? store.now
        let totals = monthly ? Summary(items:Analysis14.month(all,containing:date,now:store.now)) :
            Summary(scoped,days:days,now:store.now)
        HStack(spacing:0) {
            sidebar(all)
            Divider()
            VStack(spacing:0) {
                header(totals,date,all)
                ScrollView {
                    VStack(alignment:.leading,spacing:16) {
                        metrics(totals)
                        if monthly {
                            let report = monthlyText(totals,date)
                            HStack(alignment:.top) {
                                Text(report).lineSpacing(5).textSelection(.enabled)
                                Spacer()
                                Button("导出月报") { save(report,csv:false) }
                            }.padding(18).islandCard()
                        } else {
                            let trend = TokenTrend(scoped,days:days,now:store.now)
                            if let delta = trend.change, delta >= 100 {
                                Label("用量升高 · Token 总量达到上期同期的两倍或以上",systemImage:"exclamationmark.circle")
                                    .foregroundStyle(.orange).padding(.leading,6)
                            }
                            TrendCard(records:scoped,now:store.now,days:$days,showsPeriodPicker:false).frame(height:230)
                            if path == nil { budget(all) }
                            else if let path { tasks(path,scoped) }
                        }
                        HStack(alignment:.top,spacing:16) {
                            models(totals)
                            hours(totals.items)
                        }
                        if path == nil { projects(totals) }
                        Text("费用为 API 等价估算，非实际账单。≥ 仅计已知部分，— 表示缺少数据。")
                            .foregroundStyle(.secondary).font(.callout)
                    }.padding(.horizontal,24).padding(.bottom,25)
                }.id(monthly ? "monthly" : path ?? "all")
            }
        }
        .frame(minWidth:920,minHeight:640)
        .preferredColorScheme(.dark)
        .alert("导出失败",isPresented:Binding(get:{ !error.isEmpty },set:{ if !$0 { error = "" } })) {
            Button("好") { error = "" }
        } message: { Text(error) }
    }

    private func item(_ name:String,_ icon:String,_ selected:Bool,action:@escaping ()->Void) -> some View {
        Button(action:action) {
            HStack(spacing:10) {
                Image(systemName:icon).foregroundStyle(.cyan).frame(width:17)
                Text(name).lineLimit(1).truncationMode(.middle)
                Spacer(minLength:0)
            }.padding(10).background(.white.opacity(selected ? 0.15 : 0),in:RoundedRectangle(cornerRadius:10))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func sidebar(_ all:[Record]) -> some View {
        var paths = Set(all.map(Analysis14.project))
        if let path { paths.insert(path) }
        return VStack(alignment:.leading,spacing:5) {
            HStack(spacing:8) {
                Image(nsImage:IslandMark.brandImage).accessibilityHidden(true)
                Text("智能体岛").font(.title2.bold())
            }.padding(10)
            item("用量分析","chart.xyaxis.line",path == nil && !monthly) {
                monthly = false; store.studioProject = nil
            }
            item("使用月报","doc.text",monthly) { store.studioProject = nil; monthly = true }
            Divider().padding(.vertical,8)
            Text("项目").foregroundStyle(.secondary).padding(.leading,10)
            ScrollView {
                LazyVStack(spacing:3) {
                    ForEach(paths.sorted(),id:\.self) { key in
                        item(Analysis14.name(key),key.isEmpty ? "tray" : "folder",path == key) {
                            monthly = false; store.studioProject = key
                        }.help(key.isEmpty ? "缺少工作目录" : key)
                    }
                }
            }
            Divider()
            item("打开灵动岛","macwindow",false) { store.showIsland() }
            HStack {
                Text(store.sourceName).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button { store.refresh(manual:true) } label: { Image(systemName:"arrow.clockwise") }
                    .buttonStyle(.plain).disabled(store.refreshing).help("刷新用量")
            }.padding(10)
        }.padding(12).frame(width:194).background(.white.opacity(0.045))
    }

    private func header(_ totals:Summary,_ date:Date,_ all:[Record]) -> some View {
        let title = path.map(Analysis14.name) ?? (monthly ? "使用月报" : "用量分析")
        let cal = Calendar.current
        let dates = Set(all.compactMap { cal.dateInterval(of:.month,for:$0.date)?.start })
        let current = cal.dateInterval(of:.month,for:store.now)?.start
        return HStack(spacing:14) {
            VStack(alignment:.leading) {
                Text(title).font(.system(size:24,weight:.semibold)).lineLimit(1).truncationMode(.middle)
                if let path,!path.isEmpty {
                    Text(path).font(.caption).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary).help(path)
                }
            }
            Spacer()
            if monthly {
                Picker("月份",selection:$month) {
                    Text("本月").tag(nil as Date?)
                    ForEach(dates.filter { $0 != current }.sorted(by:>),id:\.self) { d in
                        Text(d.formatted(.dateTime.year().month())).tag(Optional(d))
                    }
                }.labelsHidden().fixedSize()
            } else {
                if let path, !path.isEmpty {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath:path,isDirectory:true)])
                    } label: { Image(systemName:"folder") }.help("在访达中显示项目")
                    Button("新建任务") {
                        store.directory = path; store.compose(.codex); store.showIsland()
                    }.help("使用 Codex 在此目录新建任务")
                }
                Picker("周期",selection:$days) {
                    Text("今日").tag(1)
                    Text("7 天").tag(7)
                    Text("30 天").tag(30)
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            Button { save(Analysis14.csv(totals.items),csv:true) } label: {
                Label("导出 CSV",systemImage:"square.and.arrow.up")
            }.disabled(totals.count == 0).help("导出当前范围的调用明细，不含对话和完整路径")
        }.padding(24)
    }

    private func metric(_ title:String,_ value:String) -> some View {
        VStack(alignment:.leading,spacing:7) {
            Text(title).foregroundStyle(.secondary)
            Text(value).font(.system(size:24,weight:.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }

    private func metrics(_ totals:Summary) -> some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:18) {
                metric("调用次数",totals.count.formatted())
                Divider()
                metric("Token 总量",totals.tokenLabel())
                Divider()
                metric("估算费用",totals.costLabel)
            }
            Divider()
            Label(insight(totals),systemImage:"chart.line.uptrend.xyaxis").foregroundStyle(.secondary)
        }.padding(18).islandCard()
    }

    private func insight(_ totals:Summary) -> String {
        guard totals.count > 0 else { return "所选时段暂无调用记录" }
        let values = Analysis14.hours(totals.items)
        let peak = values.firstIndex(of:values.max()!)!
        var message = "调用高峰 \(peak):00–\(peak + 1):00，共 \(values[peak]) 次"
        let group = UsageGroup.rows(totals.items,by:path == nil ? .project : .model)
        if let first = group.first, let t = first.tokens, let total = totals.knownUsage?.total, total > 0 {
            message += "  ·  \(first.title) 占已知 Token 的 " + (Double(t)/Double(total)).formatted(.percent.precision(.fractionLength(0)))
        }
        return message
    }

    private func budget(_ all:[Record]) -> some View {
        let limit = store.monthlyBudget
        let b = Budget14(records:all,now:store.now,limit:limit,threshold:store.budgetThreshold)
        return VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("本月预算").font(.headline)
                if let warning = b.warning { Text(warning).foregroundStyle(.orange) }
                Spacer()
                Button(limit > 0 ? "调整" : "设置预算") {
                    amount = String(format:"%.2f",limit)
                    invalid = false
                    edit = true
                }.popover(isPresented:$edit) {
                    VStack(alignment:.leading,spacing:12) {
                        Text("月度预算（美元）").font(.headline)
                        TextField("输入 0 关闭",text:$amount)
                        if invalid { Text("请输入最多 9 位整数，保留两位小数").foregroundStyle(.orange) }
                        Button("保存") {
                            invalid = !store.setBudget(amount)
                            if !invalid { edit = false }
                        }.keyboardShortcut(.defaultAction)
                    }.padding().frame(width:270)
                }
            }
            if limit > 0, let spent = b.summary.knownCost {
                ProgressView(value:min(1,spent/limit)).tint(b.warning == nil ? .cyan : .orange)
            }
            HStack {
                Text(b.summary.costLabel + (limit > 0 ? " / " + money(limit) : "  已用"))
                if limit > 0, let amount = b.summary.cost {
                    Text((amount > limit ? "超出 " : "剩余 ") + money(abs(limit-amount))).foregroundStyle(.secondary)
                }
                Spacer()
                Text("预计月底 " + money(b.forecast)).foregroundStyle(.secondary)
                    .help("从本月第一条记录至昨天，按日均估算。少于 3 个完整日或缺少单价时无预测。")
            }.monospacedDigit()
        }.padding(18).islandCard()
    }

    private func models(_ totals:Summary) -> some View {
        let rows = UsageGroup.rows(totals.items,by:.model)
        let total = Double(totals.knownUsage?.total ?? 0)
        return VStack(alignment:.leading,spacing:12) {
            Text("模型占比 · 已知 Token").font(.headline)
            if rows.isEmpty { Text("暂无数据").foregroundStyle(.secondary) }
            ForEach(rows) { row in
                let share = Double(row.tokens ?? 0)/max(1,total)
                HStack {
                    if let p = row.provider { AgentMark(agent:p).frame(width:17,height:17).help(p.rawValue) }
                    Text(row.title).lineLimit(1).truncationMode(.middle).help(row.title)
                    Spacer()
                    Text(row.tokens != nil && total > 0 ? share.formatted(.percent.precision(.fractionLength(1))) : "—")
                        .monospacedDigit().help(row.tokenText)
                }
                ProgressView(value:share).tint(.cyan)
            }
        }.frame(maxWidth:.infinity,minHeight:127,alignment:.topLeading).padding(18).islandCard()
    }

    private func hours(_ records:[Record]) -> some View {
        let data = Analysis14.hours(records)
        let peak = CGFloat(max(1,data.max() ?? 0))
        return VStack(alignment:.leading,spacing:10) {
            Text("调用时段 · 本地时间").font(.headline)
            HStack(alignment:.bottom,spacing:3) {
                ForEach(data.indices,id:\.self) { index in
                    RoundedRectangle(cornerRadius:2).fill(data[index] > 0 ? Color.cyan : Color.secondary)
                        .frame(height:max(2,72 * CGFloat(data[index])/peak))
                        .frame(height:72,alignment:.bottom).contentShape(Rectangle())
                        .help("\(index) 时 · \(data[index]) 次")
                }
            }
            HStack {
                Text("0 时"); Spacer(); Text("6 时"); Spacer()
                Text("12 时"); Spacer(); Text("18 时"); Spacer(); Text("23 时")
            }.font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,minHeight:127,alignment:.topLeading).padding(18).islandCard()
    }

    private func projects(_ totals:Summary) -> some View {
        VStack(alignment:.leading,spacing:12) {
            Text("项目排行 · 按 Token").font(.headline)
            ForEach(UsageGroup.rows(totals.items,by:.project)) { row in
                Divider()
                Button {
                    monthly = false; store.studioProject = row.id
                } label: {
                    HStack {
                        Label(row.title,systemImage:"folder").lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text("\(row.count) 次").frame(width:88,alignment:.trailing)
                        Text(row.tokenText).frame(width:112,alignment:.trailing)
                        Text(row.costText).frame(width:125,alignment:.trailing)
                        Image(systemName:"chevron.right").foregroundStyle(.secondary)
                    }.monospacedDigit().contentShape(Rectangle())
                }.buttonStyle(.plain).help(row.caption)
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(18).islandCard()
    }

    private func tasks(_ key:String,_ scoped:[Record]) -> some View {
        let month = Summary(items: Analysis14.month(scoped,containing:store.now,now:store.now))
        let rows = store.records.filter { Analysis14.project($0) == key }.sorted { $0.date > $1.date }
        return VStack(alignment:.leading,spacing:9) {
            HStack {
                Text("本月").font(.headline)
                Text("\(month.count) 次  ·  \(month.tokenLabel()) Token  ·  估算 \(month.costLabel)")
                    .monospacedDigit()
                Spacer()
                Text("累计估算 " + Summary(items:scoped).costLabel)
            }
            Divider()
            Text("最近工作台任务").font(.headline)
            if rows.isEmpty { Text("暂无任务").foregroundStyle(.secondary) }
            ForEach(rows.prefix(4)) { row in
                Button {
                    store.openRecord(row); store.showIsland()
                } label: {
                    HStack {
                        Text(row.prompt).lineLimit(1)
                        Spacer()
                        Text(row.state.rawValue).foregroundStyle(.secondary)
                        Image(systemName:"chevron.right")
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.padding(18).islandCard()
    }

    private func monthlyText(_ totals:Summary,_ date:Date) -> String {
        var lines = ["智能体岛 · " + date.formatted(.dateTime.year().month()) + "使用月报",
                     "\(totals.count) 次调用  ·  \(totals.tokenLabel()) Token  ·  估算费用 \(totals.costLabel)",
                     insight(totals)]
        for mode in [Breakdown.project,.model] {
            lines.append("\n" + mode.rawValue)
            for row in UsageGroup.rows(totals.items,by:mode) {
                lines.append("\(row.title)  ·  \(row.count) 次  ·  \(row.tokenText) Token  ·  \(row.costText)")
            }
        }
        lines.append("\n\(store.sourceName) · 费用为估算值，非实际账单。≥ 表示已知部分。")
        return lines.joined(separator:"\n")
    }

    private func save(_ text:String,csv:Bool) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [csv ? .commaSeparatedText : .plainText]
        panel.nameFieldStringValue = csv ? "智能体岛-调用明细.csv" : "智能体岛-月报.txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try text.write(to:url,atomically:true,encoding:.utf8) }
        catch { self.error = error.localizedDescription }
    }
}
#endif
