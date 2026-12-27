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

struct Chip: ViewModifier {
    var selected = false
    func body(content:Content) -> some View {
        content.background(Capsule().fill(.white.opacity(selected ? 0.31 : 0.115)))
            .overlay(Capsule().strokeBorder(LinearGradient(colors:[.white.opacity(0.24),.white.opacity(0.045),.white.opacity(0.14)],startPoint:.top,endPoint:.bottom)))
    }
}
struct IslandRoot: View {
    @ObservedObject var store: Store
    var body: some View {
        VStack(spacing:8) {
            if store.expanded {
                VStack(spacing:0) {
                    Color.clear.frame(height:store.notch)
                    header.frame(height:40)
                    if [.task,.overview,.detail].contains(store.page) {
                        tabs.frame(height:46)
                    }
                    Group {
                        switch store.page {
                        case .settings: Preferences(store:store)
                        case .history: Archive(store:store)
                        case .result: OutputView(store:store)
                        default: DashboardContent(store:store)
                        }
                    }.frame(width:556,height:[.task,.overview,.detail].contains(store.page) ? 530 : 576)
                    footer.frame(height:48)
                }
                .frame(width:IslandSize.width)
                .background {
                    ZStack {
                        Smoke()
                        LinearGradient(stops:[.init(color:.black,location:0),.init(color:.black.opacity(0.96),location:0.38),.init(color:Color(white:0.14).opacity(0.36),location:0.85),.init(color:Color(white:0.48).opacity(0.24),location:1)],startPoint:.top,endPoint:.bottom)
                    }
                }
                .clipShape(NotchShape())
                .overlay(NotchShape().stroke(LinearGradient(colors:[.clear,.white.opacity(0.24)],startPoint:.top,endPoint:.bottom),lineWidth:0.8))
                .overlay(alignment:.bottom) {
                    if !store.notice.isEmpty {
                        Text(store.notice).font(.system(size:13)).padding(.horizontal,12).padding(.vertical,9)
                            .background(.black.opacity(0.96),in:Capsule()).padding(.bottom,42).allowsHitTesting(false)
                    }
                }
            }
            capsule
        }
        .font(.system(size:14,weight:.medium)).foregroundStyle(.white)
        .buttonStyle(.plain).preferredColorScheme(.dark).tint(.white)
    }

    private func round(_ icon:String,_ label:String,_ action:@escaping ()->Void) -> some View {
        Button(action:action) {
            Image(systemName:icon).font(.system(size:13,weight:.medium)).frame(width:28,height:28).modifier(Chip())
        }.help(label).accessibilityLabel(label)
    }
    private var header: some View {
        HStack(spacing:9) {
            Button { store.back() } label: {
                HStack(spacing:6) {
                    Image(systemName:"chevron.left").font(.caption.bold())
                    Text(store.page == .task ? "用量统计" : [.detail,.overview,.history].contains(store.page) ? "返回任务" : "返回")
                }.padding(.horizontal,11).frame(height:28).modifier(Chip())
            }
            Text(title).foregroundStyle(.secondary)
            Spacer()
            if store.page == .task { round("clock.arrow.circlepath","全部任务",store.openHistory) }
            round(store.pinned ? "pin.fill" : "pin",store.pinned ? "取消固定" : "固定展开") {
                store.pinned.toggle()
                UserDefaults.standard.set(store.pinned,forKey:"pinned")
            }
            round("chevron.up","收起",store.toggle)
        }.frame(width:556)
    }
    private var title:String {
        switch store.page {
        case .task: return "新建任务"
        case .overview: return "用量统计"
        case .detail: return "用量详情"
        case .history: return "全部任务"
        case .settings: return "设置"
        case .result: return "任务详情"
        }
    }
    private var tabs: some View {
        HStack(spacing:7) {
            if store.page != .task {
                Button { store.select(nil) } label: {
                    Text("全部").padding(.horizontal,13).frame(height:28).modifier(Chip(selected:store.page == .overview))
                }
            }
            ForEach(Provider.allCases) { p in
                Button { store.select(p) } label: {
                    HStack(spacing:6) {
                        AgentMark(agent:p).frame(width:18,height:18)
                        Text(p.rawValue)
                    }.padding(.leading,6).padding(.trailing,12).frame(height:28)
                        .modifier(Chip(selected:store.agent == p && store.page != .overview))
                }
            }
            Spacer(minLength:0)
        }.frame(width:556)
    }
    private var footer: some View {
        HStack(spacing:10) {
            Text(store.refreshing ? "正在刷新…" : "更新于 " + (store.includeLocal ? store.localScanDate ?? store.refreshed : store.refreshed).formatted(date:.omitted,time:.shortened))
                .foregroundStyle(.white.opacity(0.84)).help(store.quotaError)
            if store.busy && store.page != .settings && store.page != .result {
                Button("查看执行中的任务") { if let item = store.records.first { store.openRecord(item) } }
            }
            Spacer()
            round("arrow.clockwise","刷新用量") { store.refresh(manual:true) }.disabled(store.refreshing)
            round("gearshape","设置",store.settings)
        }.frame(width:546)
    }
    private var capsule: some View {
        Button { store.toggle() } label: {
            HStack(spacing:7) {
                Circle().stroke(store.busy ? Color.orange : Color.green,lineWidth:2.2).frame(width:11,height:11)
                if store.busy { Text((store.records.first?.agent.rawValue ?? "") + "  执行中") }
                else if let quota = store.quota, quota.reset > store.now, store.agent == .codex && store.page != .overview {
                    Text("周额度  \(quota.remaining)%")
                    Text(quota.reset,style:.relative).foregroundStyle(.secondary)
                    Text("重置")
                } else {
                    let today = Summary(store.usageRecords,days:1,now:store.now)
                    Text("今日 \(today.count) 次调用")
                    Text(today.tokenLabel() + " Token").foregroundStyle(.white.opacity(0.84))
                }
            }.font(.system(size:13,weight:.semibold)).padding(.horizontal,14).frame(height:34)
                .background { Smoke().clipShape(Capsule()) }
                .background(.black.opacity(0.7),in:Capsule())
                .modifier(Chip())
        }.help("智能体岛 · 点击展开或收起")
        .contextMenu {
            Button("新建任务") { store.compose(store.agent); if !store.expanded { store.toggle() } }
            Button("退出智能体岛") { NSApp.terminate(nil) }
        }
    }
}

struct Preferences: View {
    @ObservedObject var store:Store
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
        VStack(alignment:.leading,spacing:14) {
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
                Button("保存设置",action:commit).buttonStyle(.borderedProminent).tint(.white).foregroundStyle(.black)
            }
            Divider()
            Toggle("统计本机 Codex 用量（含归档）",isOn:$store.includeLocal).toggleStyle(.switch)
            Text("本机用量约每分钟同步，按标准 API 价格估算。工作台单价只用于新建任务。账户周额度每 5 分钟刷新。")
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
        }.textFieldStyle(.roundedBorder).padding(.top,12)
        .onAppear { update(store.agent) }.onChange(of:choice) { _, p in update(p) }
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
