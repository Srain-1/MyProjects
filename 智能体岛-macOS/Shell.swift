import SwiftUI
import AppKit

struct AgentMark: View {
    let agent: Provider
    private static let images: [Provider:NSImage] = {
        var table = [Provider:NSImage]()
        for p in Provider.allCases {
            let key = p == .deepseek ? "deepseek" : p.command
            let url = Bundle.main.url(forResource:key,withExtension:"svg") ?? URL(fileURLWithPath:"Assets/"+key+".svg")
            if let image = NSImage(contentsOf:url) { table[p] = image }
        }
        return table
    }()
    var body: some View {
        ZStack {
            Circle().fill(agent == .claude ? Color.black.opacity(0.12) : Color.white)
            if let icon = Self.images[agent] {
                Image(nsImage:icon).resizable().scaledToFit().padding(agent == .agy ? 0 : 2)
            } else { Text(String(agent.rawValue.prefix(1))).foregroundStyle(.black) }
        }
    }
}

struct Smoke: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ view:NSVisualEffectView, context:Context) {}
}

struct NotchShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width, h = rect.height
        path.move(to:.zero)
        path.addLine(to:CGPoint(x:w,y:0))
        path.addQuadCurve(to:CGPoint(x:w-14,y:14),control:CGPoint(x:w-14,y:0))
        path.addLine(to:CGPoint(x:w-14,y:h-28))
        path.addQuadCurve(to:CGPoint(x:w-42,y:h),control:CGPoint(x:w-14,y:h))
        path.addLine(to:CGPoint(x:42,y:h))
        path.addQuadCurve(to:CGPoint(x:14,y:h-28),control:CGPoint(x:14,y:h))
        path.addLine(to:CGPoint(x:14,y:14))
        path.addQuadCurve(to:.zero,control:CGPoint(x:14,y:0))
        return path
    }
}

struct IslandRoot: View {
    @ObservedObject var store: Store
    @StateObject private var library: ProjectLibrary
    init(store: Store) {
        self.store = store
        _library = StateObject(wrappedValue: ProjectLibrary(testing: store.testing))
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("idleMetric") private var idleMetric = 0
    @State private var hovering = false
    @Namespace private var tabSelection
    private var showsProviders: Bool { [.overview, .task, .usage, .detail].contains(store.page) }

    var body: some View {
        ZStack(alignment:.top) {
            if store.expanded {
                VStack(spacing:0) {
                    Color.clear.frame(height:store.notch)
                    header.frame(height:40)
                    if showsProviders {
                        tabs.frame(height:46)
                    }
                    Group {
                        switch store.page {
                        case .projects: ProjectPage(store: store, library: library)
                        case .tasks: TaskCenter(store:store)
                        case .settings: Preferences(store:store)
                        case .history: Archive(store:store)
                        case .result: OutputView(store:store)
                        default: DashboardContent(store:store)
                        }
                    }.frame(width:556,height:showsProviders ? 530 : 576)
                    footer.frame(height:48)
                }
                .frame(width:IslandSize.width)
                .background { IslandGlass() }
                .clipShape(NotchShape())
                .overlay(NotchShape().stroke(LinearGradient(colors:[.clear,.white.opacity(0.10),.white.opacity(0.40)],startPoint:.top,endPoint:.bottom),lineWidth:0.85).allowsHitTesting(false))
                .overlay(alignment:.bottom) {
                    if !store.notice.isEmpty {
                        Text(store.notice).font(.system(size:13)).padding(.horizontal,12).padding(.vertical,9)
                            .background(.black.opacity(0.96),in:Capsule()).padding(.bottom,42).allowsHitTesting(false)
                    }
                }
                .transition(.scale(scale:0.38,anchor:.top).combined(with:.opacity))
            }
            capsule
                .padding(.top, store.expanded ? store.notch + 672 : (store.canvasExpanded ? store.collapsedInset : 0))
        }
        .font(.system(size:14,weight:.regular)).foregroundStyle(.white)
        .buttonStyle(.plain).preferredColorScheme(.dark).tint(.white)
    }

    private func round(_ icon:String,_ label:String,_ action:@escaping ()->Void) -> some View {
        Button(action:action) {
            Image(systemName:icon).font(.system(size:13,weight:.medium)).frame(width:28,height:28).modifier(Chip())
        }.help(label).accessibilityLabel(label)
    }
    private var header: some View {
        HStack(spacing:6) {
            HStack(alignment:.bottom, spacing:2.5) {
                ForEach([7,12,17], id:\.self) { height in
                    Capsule().fill(height == 17 ? Color.green : .white)
                        .frame(width:4.5,height:CGFloat(height))
                }
            }
            Text("智能体岛").font(.system(size:17, weight:.semibold))
            Spacer()
            ForEach([Page.overview, .tasks, .usage, .projects, .settings], id:\.self) { page in
                let labels: [Page:String] = [.overview:"总览",.tasks:"任务",.usage:"用量",.projects:"项目",.settings:"设置"]
                let selected = store.page.section == page
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration:0.22)) { store.navigate(page) }
                } label: {
                    Text(labels[page] ?? "").font(.system(size:15,weight:selected ? .semibold : .medium))
                        .frame(width:58,height:29)
                         .background {
                            if selected {
                                Color.clear.modifier(Chip(selected:true)).matchedGeometryEffect(id:"tab",in:tabSelection)
                            }
                        }
                        .contentShape(Capsule())
                }.accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer()
            round("arrow.up.left.and.arrow.down.right","打开分析工作台") { store.openStudio(nil) }
            round(store.pinned ? "pin.fill" : "pin",store.pinned ? "取消固定" : "固定展开") {
                store.pinned.toggle()
                UserDefaults.standard.set(store.pinned,forKey:"pinned")
            }
            round("chevron.up","收起",store.toggle)
        }.frame(width:550)
    }
    private var tabs: some View {
        HStack(spacing:7) {
            if store.page.section == .usage {
                Button { store.select(nil) } label: {
                    Text("全部").padding(.horizontal,13).frame(height:28).modifier(Chip(selected:store.page == .usage))
                }
            }
            ForEach(Provider.allCases) { p in
                Button { store.select(p) } label: {
                    HStack(spacing:6) {
                        AgentMark(agent:p).frame(width:18,height:18)
                        Text(p.rawValue)
                    }.font(.system(size:13.5,weight:.medium))
                        .padding(.leading,6).padding(.trailing,12).frame(height:29)
                        .modifier(Chip(selected:store.agent == p && store.page != .usage))
                }
            }
            Spacer(minLength:0)
        }.frame(width:556)
    }
    private var footer: some View {
        ZStack {
            HStack {
                Text(store.refreshing ? "正在刷新…" : "更新于 " + ((store.includeLocal || store.claudeEnabled) ? store.localScanDate ?? store.refreshed : store.refreshed).formatted(date:.omitted,time:.shortened))
                    .font(.system(size:13)).foregroundStyle(.white.opacity(0.86)).help(store.quotaError)
                Spacer()
                round("arrow.clockwise","刷新用量") { store.refresh(manual:true) }.disabled(store.refreshing)
            }
            switch store.page {
            case .projects:
                Button { library.add(store) } label: {
                    Label("添加项目",systemImage:"plus").padding(.horizontal,17).frame(height:32).modifier(Chip())
                }
            case .usage:
                Button { store.openStudio(nil) } label: {
                    Label("分析工作台", systemImage:"chart.xyaxis.line")
                        .fontWeight(.semibold).foregroundStyle(.black).padding(.horizontal,17)
                        .frame(height:32).background(.white,in:Capsule())
                }
            case .overview,.tasks:
                Button { store.compose(store.agent) } label: {
                    Label("新建任务",systemImage:"plus").font(.system(size:14,weight:.semibold))
                        .foregroundStyle(.black).padding(.horizontal,19).frame(height:32)
                        .background(.white,in:Capsule())
                }.keyboardShortcut("n", modifiers:.command)
            default:
                Button(action:store.back) {
                    Label("返回",systemImage:"chevron.left").padding(.horizontal,16).frame(height:30).modifier(Chip())
                }
            }
        }.frame(width:546)
    }
    private var capsule: some View {
        let warning = store.quotaWarning
        let window = store.weekly ?? store.fiveHour
        let remaining = warning?.remaining ?? window?.remaining
        let tint = remaining.map { QuotaLevel(remaining:$0,warningThreshold:store.warningThreshold).color } ?? Color.secondary
        let isHovering = hovering && !store.expanded
        return Button { store.toggle() } label: {
            HStack(spacing:8) {
                if let message = store.capsuleMessage {
                    Image(systemName:"checklist")
                    Text(message)
                } else {
                    if store.busy { Pulse14() }
                    else if warning != nil { Image(systemName:"exclamationmark.triangle.fill").foregroundStyle(tint) }
                    else { Circle().stroke(tint,lineWidth:2.2).frame(width:10,height:10) }
                    if let warning {
                        Text("\(warning.label)剩余 \(warning.remaining)%").foregroundStyle(tint)
                    } else if store.busy, let running = store.running {
                        Text(running.agent.rawValue)
                    } else if let window {
                        Text((store.weekly == nil ? "5 小时 " : isHovering ? "周额度 " : "Codex  ") + "\(window.remaining)%")
                    } else { Text("智能体岛") }
                    Text("·").foregroundStyle(.secondary)
                    if store.busy { Text("任务运行中") }
                    else if store.pending != nil { Text("1 个待确认").foregroundStyle(.orange) }
                    else if isHovering, let five = store.fiveHour, store.weekly != nil, warning == nil {
                        Text("5 小时 \(five.remaining)%")
                        Text(Summary(store.usageRecords,days:1,now:store.now).costLabel)
                    } else if let budget = store.budgetMessage, warning == nil {
                        Text(budget).foregroundStyle(.orange)
                    } else {
                        let today = Summary(store.usageRecords,days:1,now:store.now)
                        switch idleMetric {
                        case 1: Text("今日 \(today.tokenLabel()) Token")
                        case 2: Text("估算 " + today.costLabel)
                        default: Text("今日 \(today.count) 次调用")
                        }
                    }
                }
                if isHovering { Image(systemName:"chevron.down").font(.caption.bold()) }
            }.font(.system(size:13,weight:.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.80)
                .padding(.horizontal,isHovering ? 18 : 14).frame(maxWidth:286).fixedSize(horizontal:true,vertical:false).frame(height:34)
                .background {
                    Smoke().overlay(Color.black.opacity(0.48)).clipShape(Capsule())
                }
                .overlay(Capsule().strokeBorder(.white.opacity(0.24),lineWidth:0.75).allowsHitTesting(false))
                .contentShape(Capsule())
        }
        .onHover { hovering = $0 }
        .animation(reduceMotion ? nil : .snappy(duration:0.19),value:isHovering)
        .animation(reduceMotion ? nil : .snappy(duration:0.22),value:store.busy)
        .help("智能体岛 · 点击展开或收起 · Codex " + (warning?.label ?? (store.weekly == nil ? "5 小时" : "每周")) + "剩余额度")
        .contextMenu {
            Button("分析工作台") { store.openStudio(nil) }
            Menu("切换智能体") {
                ForEach(Provider.allCases) { provider in
                    Button(provider.rawValue) {
                        store.navigate(.overview)
                        store.select(provider)
                        store.showIsland()
                    }
                }
            }
            Divider()
            Button("新建任务") { store.compose(store.agent); if !store.expanded { store.toggle() } }
            Button("退出智能体岛") { NSApp.terminate(nil) }
        }
    }
}

struct Preferences: View {
    @ObservedObject var store:Store
    @State private var tab = 0
    @State private var choice = Provider.codex
    @State private var model = ""
    @State private var secret = ""
    @State private var prices = ["","",""]
    @State private var message = ""
    @State private var connected = false
    private let labels = ["输入","缓存读取","输出"]
    private func update(_ p:Provider) {
        choice = p
        connected = store.available(p)
        secret = ""
        model = store.model(p)
        let rates = store.rates(p)
        prices = [rates.input, rates.cached, rates.output].map { $0.map { String($0) } ?? "" }
        message = ""
    }
    private func commit() {
        let parsed = prices.map { Double($0.trimmingCharacters(in:.whitespaces).replacingOccurrences(of:",",with:".")) }
        for i in prices.indices where !prices[i].isEmpty {
            guard let number = parsed[i], number.isFinite, number >= 0, number < 1e9 else { message = "请输入有效的非负单价。"; return }
        }
        do {
            try store.saveSettings(choice,model:model.trimmingCharacters(in:.whitespacesAndNewlines),
                                   rates:Rates(input:parsed[0],cached:parsed[1],output:parsed[2]),
                                   secret:secret.trimmingCharacters(in:.whitespacesAndNewlines))
            update(choice)
        } catch { message = error.localizedDescription }
    }
    var body:some View {
        VStack(spacing:12) {
            Picker("设置分类", selection:$tab) {
                Text("智能体").tag(0)
                Text("连接检测").tag(1)
                Text("预算与外观").tag(2)
                Text("系统").tag(3)
            }.pickerStyle(.segmented).labelsHidden()
            ScrollView {
                Group {
                    switch tab {
                    case 1: Connections14(store:store)
                    case 2: Personal14(store:store)
                    case 3: SystemPreferences14(system:store.system)
                    default: agentSettings
                    }
                }.frame(width:520).padding(.vertical,5)
            }.id(tab).frame(maxWidth:.infinity)
        }.padding(.top,12)
        .onAppear { update(store.agent) }.onChange(of:choice) { _, p in update(p) }
    }
    private var agentSettings:some View {
        VStack(alignment:.leading,spacing:11) {
            Picker("智能体",selection:$choice) {
                ForEach(Provider.allCases) { p in Text(p.rawValue).tag(p) }
            }.pickerStyle(.segmented).labelsHidden()
            VStack(alignment:.leading,spacing:13) {
                HStack {
                    AgentMark(agent:choice).frame(width:22,height:22)
                    Text(choice.rawValue).font(.headline)
                    Spacer()
                    Circle().fill(connected ? Color.green : Color.orange).frame(width:7,height:7)
                    Text(choice == .deepseek ? (connected ? "密钥已保存" : "待配置密钥") : (connected ? "检测到本机命令" : "未检测到命令")).font(.callout)
                }
                if choice == .deepseek {
                    SecureField("API Key · 保存至系统钥匙串，留空保持不变",text:$secret)
                    Text("仅发送输入的文本到 api.deepseek.com，不读取项目文件。").font(.callout).foregroundStyle(.secondary)
                } else {
                    Text("通过本机 \(choice.command) 执行只读分析。请先安装并登录，登录状态以实际调用为准。")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    if choice == .codex && !store.quotaError.isEmpty {
                        Text(store.quotaError).font(.caption).lineLimit(2).foregroundStyle(.orange)
                    }
                }
                HStack { Text("模型"); TextField("留空使用默认模型",text:$model) }
            }.padding(16).islandCard()
            VStack(alignment:.leading,spacing:10) {
                Text("估算单价 · 美元 / 百万 Token").font(.headline)
                HStack(spacing:14) {
                    ForEach(0..<3,id:\.self) { i in
                        VStack(alignment:.leading) { Text(labels[i]); TextField("未设置",text:$prices[i]) }
                    }
                }
                Text("工作台任务按上方单价估算，缺失时显示 —。已记录的费用保持不变。").font(.callout).foregroundStyle(.secondary)
            }.padding(16).islandCard()
            HStack {
                Text(message).font(.caption).foregroundStyle(.orange).lineLimit(2)
                Spacer()
                Button(action:commit) {
                    Text("保存设置").fontWeight(.semibold).padding(.horizontal,16).frame(height:30)
                        .foregroundStyle(.black).background(.white,in:Capsule())
                }
            }
            Divider()
            HStack {
                Toggle("统计本机 Codex 用量",isOn:$store.includeLocal).toggleStyle(.switch).tint(.green)
                Spacer()
                Picker("低额度提醒", selection:$store.warningThreshold) {
                    Text("关闭").tag(0)
                    ForEach([10,20,30],id:\.self) { percent in
                        Text("剩余 \(percent)%").tag(percent)
                    }
                }.fixedSize().help("达到设定阈值时，在总览和收起的胶囊内持续提醒")
            }
            Text("本机用量约每分钟同步，按标准 API 价格估算。工作台单价只用于新建任务。账户额度每 5 分钟刷新。")
                .foregroundStyle(.secondary).font(.callout).fixedSize(horizontal:false,vertical:true)
            Spacer(minLength:0)
            HStack {
                Button("查看本地记录文件夹") {
                    let folder = History.file.deletingLastPathComponent()
                    try? FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
                    NSWorkspace.shared.open(folder)
                }
                Spacer()
                Button("退出智能体岛") { NSApp.terminate(nil) }
            }.padding(.bottom,12)
        }.textFieldStyle(.roundedBorder)
    }
}

struct Archive: View {
    @ObservedObject var store:Store
    @State private var filter = ""
    var body: some View {
        VStack(spacing:12) {
            TextField("搜索任务或智能体",text:$filter).textFieldStyle(.roundedBorder)
            let entries = store.records.filter { filter.isEmpty || $0.prompt.localizedCaseInsensitiveContains(filter) || $0.agent.rawValue.localizedCaseInsensitiveContains(filter) }
            if entries.isEmpty { Text("暂无匹配记录").foregroundStyle(.secondary).padding(.top,60) }
            ScrollView {
                LazyVStack(spacing:0) {
                    ForEach(entries) { row in
                        Button { store.openRecord(row) } label: {
                            HStack {
                                AgentMark(agent:row.agent).frame(width:20,height:20)
                                VStack(alignment:.leading,spacing:5) {
                                    Text(row.prompt).lineLimit(1)
                                    Text(row.agent.rawValue+" · "+row.state.rawValue+" · "+row.date.formatted())
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(money(row.cost)).monospacedDigit()
                                Image(systemName:"chevron.right")
                            }.padding(12).contentShape(Rectangle())
                        }
                        Divider()
                    }
                }
            }
        }.padding(.top,12)
    }
}

struct OutputView: View {
    @ObservedObject var store: Store
    var body: some View {
        if let r = store.records.first(where: { $0.id == store.selected }) {
            VStack(alignment:.leading,spacing:12) {
                HStack {
                    AgentMark(agent:r.agent).frame(width:22,height:22)
                    Text(r.agent.rawValue)
                    Text(r.state.rawValue).foregroundStyle(.secondary)
                    Spacer()
                    Text(r.date.formatted()).font(.callout).foregroundStyle(.secondary)
                }
                if r.agent != .deepseek { Text(r.directory).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
                ScrollView {
                    VStack(alignment:.leading,spacing:14) {
                        Text(r.prompt).foregroundStyle(.secondary)
                        Divider()
                        if r.state == .running {
                            HStack { ProgressView().controlSize(.small); Text("等待 \(r.agent.rawValue) 回复…") }
                        } else {
                            Text(r.reply).lineSpacing(4).fixedSize(horizontal:false,vertical:true)
                        }
                    }.textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).padding(16)
                }.islandCard()
                HStack {
                    Text("输入 " + shortNumber(r.usage?.input) + "  ·  输出 " + shortNumber(r.usage?.output) + "  ·  " + money(r.cost))
                        .font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    if r.state == .running { Button("停止任务",action:store.stop).buttonStyle(.bordered) }
                    else {
                        Button("复制") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(r.reply,forType:.string)
                            store.flash("已复制")
                        }
                        Button("再次编辑") {
                            store.draft = r.prompt
                            if r.agent != .deepseek { store.directory = r.directory }
                            store.compose(r.agent)
                        }.buttonStyle(.bordered)
                    }
                }
            }.padding(.vertical,10)
        }
    }
}
