import SwiftUI
import AppKit

private extension Record {
    var source: String {
        let project = URL(fileURLWithPath:directory).lastPathComponent
        return agent.rawValue + (agent == .deepseek ? "  ·  仅文本" : "  ·  " + project)
    }
}

private struct Elapsed: View {
    let start: Date
    var body: some View {
        TimelineView(.periodic(from: start, by: 1)) { tick in
            let seconds = max(0, Int(tick.date.timeIntervalSince(start)))
            Text(String(format: "%02d:%02d", seconds / 60, seconds % 60)).monospacedDigit()
        }
    }
}

private struct TaskIcon: View {
    let state: Record.State
    @State private var rotating = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        switch state {
        case .running:
            Circle().trim(from:0.06,to:0.81)
                .stroke(AngularGradient(colors:[.blue.opacity(0.18),.blue,.cyan],center:.center),
                        style:StrokeStyle(lineWidth:2.5,lineCap:.round))
                .frame(width:20,height:20)
                .rotationEffect(.degrees(rotating && !reduceMotion ? 360 : 0))
                .animation(reduceMotion ? nil : .linear(duration:1.1).repeatForever(autoreverses:false), value:rotating)
                .onAppear { rotating = true }
                .accessibilityLabel("运行中")
        case .success: Image(systemName:"checkmark.circle").foregroundStyle(.green)
        case .stopped: Image(systemName:"stop.circle").foregroundStyle(.secondary)
        case .failure: Image(systemName:"xmark.circle").foregroundStyle(.red)
        }
    }
}

private struct ActivityTrack: View {
    @State private var moving = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        GeometryReader { geo in
            Capsule().fill(.white.opacity(0.18))
                .overlay(alignment:.leading) {
                    LinearGradient(colors:[.clear,.white.opacity(0.8),.clear],startPoint:.leading,endPoint:.trailing)
                        .frame(width:geo.size.width * 0.24)
                        .offset(x:geo.size.width * (moving && !reduceMotion ? 0.76 : 0))
                        .animation(reduceMotion ? nil : .easeInOut(duration:1.5).repeatForever(),value:moving)
                }.clipShape(Capsule())
        }.frame(height:7).onAppear { moving = true }.accessibilityHidden(true)
    }
}

struct TaskSummary: View {
    @ObservedObject var store: Store
    var body: some View {
        let entry = store.running ?? store.pending ?? store.records.first
        let waiting = entry != nil && entry?.id == store.pending?.id
        Button {
            if let entry, !waiting { store.openRecord(entry) }
            else { store.navigate(.tasks) }
        } label: {
            HStack(spacing:15) {
                if waiting { Image(systemName:"exclamationmark.circle").foregroundStyle(.orange) }
                else if let entry { TaskIcon(state:entry.state) }
                else { Image(systemName:"checklist").foregroundStyle(.secondary) }
                VStack(alignment:.leading,spacing:5) {
                    Text(entry?.prompt ?? "暂无工作台任务").font(.system(size:16,weight:.semibold))
                    Text(entry?.source ?? "新建任务后，在这里查看进度").font(.system(size:13)).foregroundStyle(.secondary)
                }.lineLimit(1)
                Spacer()
                Group {
                    if waiting { Text("待确认").foregroundStyle(.orange) }
                    else if let entry, entry.state == .running { Elapsed(start:entry.date) }
                    else { Text(entry?.state.rawValue ?? "任务中心") }
                    Image(systemName:"chevron.right").font(.caption.bold())
                }.fixedSize()
            }.padding(.horizontal,20).frame(height:69).islandCard().contentShape(Rectangle())
        }
    }
}

struct TaskCenter: View {
    @ObservedObject var store: Store
    private enum Filter: String, CaseIterable {
        case all = "全部", running = "运行中", pending = "待确认", completed = "已完成"
    }
    @State private var filter = Filter.all
    @State private var inspecting = false

    private func label(_ value: Filter) -> String {
        switch value {
        case .running: return "运行中 \(store.busy ? 1 : 0)"
        case .pending: return "待确认 \(store.pending == nil ? 0 : 1)"
        default: return value.rawValue
        }
    }

    var body: some View {
        VStack(spacing:12) {
            HStack {
                HStack(spacing:0) {
                    ForEach(Filter.allCases,id:\.self) { value in
                        Button { filter = value } label: {
                            Text(label(value)).padding(.horizontal,16).frame(height:28)
                                .background { if filter == value { Capsule().fill(.white.opacity(0.23)).modifier(Chip()) } }
                                .contentShape(Capsule())
                        }
                    }
                }.padding(3).modifier(Chip())
                Spacer()
                Button(action:store.openHistory) {
                    Image(systemName:"magnifyingglass").frame(width:42,height:34).modifier(Chip())
                }.help("搜索工作台任务").accessibilityLabel("搜索工作台任务")
            }
            let finished = store.records.filter { filter == .completed ? $0.state == .success : $0.state != .running }
            let running = filter == .running || filter == .all ? store.running : nil
            let waiting = filter == .pending || filter == .all ? store.pending : nil
            let hasHistory = (filter == .all || filter == .completed) && !finished.isEmpty
            if let running { runningCard(running) }
            if let waiting { pendingCard(waiting) }
            if hasHistory { history(finished) }
            else if running == nil && waiting == nil {
                VStack(spacing:14) {
                    Image(systemName:"tray").font(.system(size:30)).foregroundStyle(.secondary)
                    Text(filter == .all ? "暂无工作台任务" : "暂无" + filter.rawValue + "的任务")
                        .font(.system(size:17,weight:.semibold))
                    Text(filter == .pending ? "新建任务时选择「稍后确认」，授权前不会发送。" : "在这里查看从智能体岛发送的任务。")
                        .foregroundStyle(.secondary).font(.callout)
                }.frame(maxWidth:.infinity,maxHeight:.infinity).islandCard()
            } else { Spacer(minLength:0) }
        }.padding(.top,10)
        .onChange(of:store.busy) { _, active in
            if filter == .running || (active && filter == .pending) { filter = .all }
        }
    }

    private func runningCard(_ entry:Record) -> some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                AgentMark(agent:entry.agent).frame(width:26,height:26)
                Text(entry.source).lineLimit(1)
                Spacer()
                TaskIcon(state:.running)
                Text("运行中")
                Elapsed(start:entry.date)
            }
            Text(entry.prompt).font(.system(size:20,weight:.semibold)).lineLimit(1)
            Text("正在等待 \(entry.agent.rawValue) 回复…").foregroundStyle(.white.opacity(0.82))
            ActivityTrack()
            Divider()
            HStack(spacing:18) {
                if entry.agent != .deepseek {
                    Button {
                        if !NSWorkspace.shared.open(URL(fileURLWithPath:entry.directory)) { store.flash("项目目录不可用") }
                    } label: { Label("打开项目 ↗",systemImage:"folder") }
                }
                Spacer()
                Button("查看详情  ›") { store.openRecord(entry) }
                Button(action:store.stop) {
                    Label("停止",systemImage:"stop.fill").padding(.horizontal,15).frame(height:30).modifier(Chip())
                }
            }
        }.padding(.horizontal,17).frame(height:195).islandCard()
    }

    private func pendingCard(_ entry:Record) -> some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                AgentMark(agent:entry.agent).frame(width:25,height:25)
                Text(entry.source).lineLimit(1).help(entry.agent == .deepseek ? "仅发送文本" : entry.directory)
                Spacer()
                Label("待确认",systemImage:"exclamationmark.circle").foregroundStyle(.orange)
            }
            Button { inspecting = true } label: {
                HStack {
                    Text(entry.prompt).font(.system(size:18,weight:.semibold)).lineLimit(1)
                    Spacer()
                    Image(systemName:"chevron.right").font(.caption)
                }.contentShape(Rectangle())
            }.help("查看完整请求")
            .popover(isPresented:$inspecting) {
                VStack(alignment:.leading,spacing:10) {
                    Text(entry.agent.rawValue + " · " + (entry.model.isEmpty ? "默认模型" : entry.model)).font(.headline)
                    if entry.agent != .deepseek { Text(entry.directory).foregroundStyle(.secondary) }
                    ScrollView { Text(entry.prompt).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) }
                }.padding().frame(width:390,height:240)
            }
            HStack {
                Text(store.busy ? "当前任务结束后可确认" : entry.agent == .deepseek ? "仅发送输入文本" : "发送任务并只读分析项目")
                    .font(.system(size:13)).foregroundStyle(.secondary)
                Spacer()
                Button { store.reject(entry.id) } label: {
                    Text("拒绝").padding(.horizontal,16).frame(height:30).modifier(Chip())
                }
                Button { store.approve(entry.id) } label: {
                    Text("仅允许这次").fontWeight(.semibold).foregroundStyle(.black)
                        .padding(.horizontal,16).frame(height:30).background(.white,in:Capsule())
                }.disabled(store.busy)
            }
        }.padding(.horizontal,17).frame(height:134).islandCard()
    }

    private func history(_ entries:[Record]) -> some View {
        VStack(spacing:0) {
            HStack {
                Text(filter == .completed ? "已完成" : entries.allSatisfy { $0.state == .success } ? "最近完成" : "最近任务").font(.system(size:16,weight:.semibold))
                Spacer()
                Button("查看全部  ›",action:store.openHistory)
            }.frame(height:40)
            ScrollView {
                LazyVStack(spacing:0) {
                    ForEach(entries) { item in
                        if item.id != entries.first?.id { Divider() }
                        Button { store.openRecord(item) } label: {
                            HStack(spacing:12) {
                                TaskIcon(state:item.state).font(.system(size:17))
                                Text(item.prompt).lineLimit(1)
                                Spacer()
                                Text(Calendar.current.isDateInToday(item.date) ? item.date.formatted(date:.omitted,time:.shortened) : item.date.formatted(date:.abbreviated,time:.omitted))
                                    .fixedSize().foregroundStyle(.white.opacity(0.84))
                                Image(systemName:"chevron.right").font(.caption.bold())
                            }.frame(height:40).contentShape(Rectangle())
                        }.help(item.source + " · " + item.state.rawValue)
                    }
                }
            }
        }.padding(.horizontal,17).padding(.bottom,6).islandCard()
    }
}
