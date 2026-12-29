import SwiftUI

struct StudioContainer14: View {
    @ObservedObject var store: Store
    var body: some View {
        GeometryReader { size in
            let scale = min(1, size.size.width / 920, size.size.height / 640)
            Studio14(store:store)
                .frame(width:size.size.width / max(0.1,scale), height:size.size.height / max(0.1,scale))
                .background(IslandGlass())
                .scaleEffect(scale,anchor:.topLeading)
        }
        .preferredColorScheme(.dark)
    }
}

struct Pulse14: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        TimelineView(.animation(minimumInterval:1/24, paused:reduce)) { tick in
            let time = tick.date.timeIntervalSinceReferenceDate
            HStack(spacing:2) {
                ForEach(0..<5) { i in
                    let h = reduce ? [6,11,17,11,6][i] : Int(10 + 6 * sin(7*time + Double(i)*1.5))
                    Capsule().fill(.cyan).frame(width:2.5, height:CGFloat(h))
                }
            }.frame(height:18)
        }.accessibilityLabel("任务运行中")
    }
}

extension Store {
    var budgetMessage: String? {
        guard monthlyBudget > 0 else { return nil }
        return Budget14(records:usageRecords,now:now,limit:monthlyBudget,threshold:budgetThreshold).warning
    }
    var sourceName: String {
        (includeLocal || claudeEnabled) ? "本机与工作台用量" : "工作台用量"
    }
}

// Keep the compact surface useful even if no tasks were sent from the island.
struct Insight14: View {
    @ObservedObject var store: Store
    private var insight: String {
        let rows = Summary(store.usageRecords,days:1,now:store.now).items
        guard !rows.isEmpty else { return "查看项目用量、预算和月报" }
        let projects = UsageGroup.rows(rows,by:.project)
        let peak = Dictionary(grouping:rows) { Calendar.current.component(.hour,from:$0.date) }
            .mapValues { Summary(items:$0).knownUsage?.total ?? 0 }
            .max { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }
        var labels: [String] = []
        if let peak, peak.value > 0 { labels.append("用量高峰 " + String(format:"%02d:00",peak.key)) }
        if let top = projects.first, !top.id.isEmpty, let n = top.tokens,
           let total = Summary(items:rows).tokens, total > 0 {
            labels.append(top.title + " 占 " + String(format:"%.0f%%",Double(n)*100/Double(total)))
        }
        return labels.isEmpty ? "今日共调用 \(rows.count) 次" : labels.joined(separator:"  ·  ")
    }
    var body: some View {
        let alert = store.budgetMessage
        Button { store.openStudio(nil) } label: {
            HStack(spacing:14) {
                Image(systemName:alert == nil ? "chart.xyaxis.line" : "exclamationmark.circle")
                    .font(.title2).foregroundStyle(alert == nil ? Color.cyan : .orange)
                VStack(alignment:.leading,spacing:5) {
                    Text(alert == nil ? "今日洞察" : "月度预算提醒").font(.system(size:15,weight:.semibold))
                    Text(alert ?? insight).font(.system(size:13)).foregroundStyle(.white.opacity(0.82))
                }.lineLimit(1)
                Spacer()
                Label("分析工作台",systemImage:"arrow.up.right.square").font(.callout).fixedSize()
            }.padding(.horizontal,18).frame(height:69).islandCard().contentShape(Rectangle())
        }
    }
}

struct Personal14: View {
    @ObservedObject var store:Store
    @AppStorage("islandTone") private var tone = 0
    @AppStorage("islandOpacity") private var opacity = 0.32
    @AppStorage("idleMetric") private var metric = 0
    @State private var amount = ""
    @State private var feedback = ""
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            Text("月度预算").font(.headline)
            HStack {
                Text("US$")
                TextField("0 表示关闭",text:$amount).frame(width:110)
                    .textFieldStyle(.roundedBorder).onSubmit(save)
                Button("保存",action:save).buttonStyle(.bordered)
                Spacer()
                Picker("提醒比例",selection:$store.budgetThreshold) {
                    ForEach([80,90,100], id:\.self) { Text("\($0)%").tag($0) }
                }.frame(width:152)
            }
            Text(feedback.isEmpty ? "按当月已知 API 估算费用提醒，不影响任务执行。订阅额度单独显示。" : feedback)
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Divider()
            Text("灵动岛外观").font(.headline)
            Picker("玻璃色调",selection:$tone) {
                Text("石墨").tag(0)
                Text("深海").tag(1)
                Text("暖灰").tag(2)
            }.pickerStyle(.segmented)
            HStack {
                Text("底色浓度")
                Slider(value:$opacity,in:0.18...0.8,step:0.01)
                Text("\(Int((opacity*100).rounded()))%").monospacedDigit()
            }
            Picker("空闲时显示",selection:$metric) {
                Text("今日调用").tag(0)
                Text("今日 Token").tag(1)
                Text("估算费用").tag(2)
            }.pickerStyle(.segmented)
            HStack {
                Button("恢复默认外观") { tone = 0; opacity = 0.32; metric = 0 }
                Spacer()
                Button("打开分析工作台") { store.openStudio(nil) }
            }
        }.padding(16).islandCard()
        .onAppear { syncAmount() }
        .onChange(of:store.monthlyBudget) { syncAmount() }
    }
    private func syncAmount() {
        amount = store.monthlyBudget == 0 ? "" : String(format:"%.2f",store.monthlyBudget)
    }
    private func save() {
        guard store.setBudget(amount) else { feedback = "请输入非负金额，最多两位小数。输入 0 关闭。"; return }
        feedback = store.monthlyBudget == 0 ? "已关闭月度预算" : "已保存月度预算 " + money(store.monthlyBudget)
    }
}
