import AppKit
import SwiftUI
@main struct Checks {
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let store = Store(testing:true)
        let version = try System14.releaseVersion(Data(contentsOf:URL(fileURLWithPath:"Info.plist")))
        precondition(version == "1.4.1")
        precondition((try? System14.releaseVersion(Data())) == nil)
        precondition(!store.system.shortcut && !store.system.desktop && !store.system.hideFullscreen)
        let mixed = Store(testing:true)
        mixed.includeLocal = false
        mixed.localClaude = [Record(agent:.claude,prompt:"",directory:"/tmp")]
        precondition(mixed.usageRecords.isEmpty)
        mixed.claudeEnabled = true
        precondition(mixed.usageRecords.count == 1 && mixed.sourceName.contains("本机"))
        print("PASS · 版本校验、系统默认关闭、Claude 来源独立筛选")
        precondition(store.page == .overview && store.agent == .codex)
        precondition(store.monthlyBudget == 0 && store.budgetThreshold == 80)
        precondition(!store.setBudget("-0.5") && !store.setBudget("nan") && !store.setBudget("inf"))
        precondition(store.setBudget(" 12.75 ") && store.monthlyBudget == 12.75)
        precondition(!store.setBudget("abc") && store.monthlyBudget == 12.75)
        precondition(store.setBudget("0") && store.monthlyBudget == 0)
        precondition(store.capsuleMessage == nil)
        store.reportCompletion(.success, tokens: 421)
        precondition(store.capsuleMessage?.contains("421") == true)
        store.busy = true
        precondition(store.capsuleMessage == nil)
        store.busy = false
        print("PASS · 预算校验、任务完成反馈与运行状态优先级")
        store.quota = Quota(fiveHour:QuotaWindow(remaining:0,reset:store.now.addingTimeInterval(1)),
                            weekly:QuotaWindow(remaining:10,reset:store.now.addingTimeInterval(20)))
        precondition(store.fiveHour?.remaining == 0 && store.weekly?.remaining == 10)
        precondition(store.warningThreshold == 20 && store.quotaWarning?.remaining == 0)
        precondition(store.quotaWarning?.label == "5 小时")
        precondition(store.capsuleMessage == nil)
        precondition(QuotaLevel(remaining: 5) == .critical && QuotaLevel(remaining: 6) == .low)
        precondition(QuotaLevel(remaining: 20) == .low && QuotaLevel(remaining: 21) == .normal)
        precondition(QuotaLevel(remaining: 29, warningThreshold: 30) == .low)
        precondition(QuotaLevel(remaining: 11, warningThreshold: 10) == .normal)
        precondition(QuotaLevel(remaining: 5, warningThreshold: 0) == .critical)
        store.now = store.now.addingTimeInterval(2)
        precondition(store.quotaWarning?.label == "每周")
        store.warningThreshold = 0
        precondition(store.quotaWarning == nil)
        store.warningThreshold = 10
        precondition(store.quotaWarning?.remaining == 10)
        store.now = store.now.addingTimeInterval(20)
        precondition(store.quotaWarning == nil)
        store.now = store.now.addingTimeInterval(-20)
        print("PASS · 提醒阈值、双窗口优先级及独立过期")
        precondition(store.fiveHour == nil && store.weekly?.remaining == 10)
        store.select(.claude)
        precondition(store.page == .overview && store.agent == .claude)
        store.navigate(.projects)
        precondition(store.page == .projects)
        store.navigate(.tasks)
        precondition(store.page == .tasks)
        store.navigate(.overview)
        store.compose(.claude)
        precondition(store.page == .task && store.agent == .claude)
        store.draft = "  "
        store.send()
        precondition(store.records.isEmpty)
        store.select(.codex)
        precondition(store.page == .task && store.agent == .codex)
        store.back()
        precondition(store.page == .overview)
        store.compose(.codex)
        store.settings()
        store.compose(.codex)
        store.back()
        precondition(store.page == .overview, "从设置页通过胶囊重开任务应保留最初的返回页")
        store.navigate(.usage)
        store.select(.codex)
        precondition(store.page == .detail && store.agent == .codex)
        store.settings()
        precondition(store.page == .settings)
        store.back()
        precondition(store.page == .detail)
        store.compose(.codex)
        store.draft = "本地测试"
        store.send()
        precondition(store.records.isEmpty && store.page == .settings)
        store.back()
        let fixture = Store(testing:true, operation: { r, rates in
            precondition(r.agent == .codex && r.prompt == "本地测试")
            let json = """
            {"type":"item.completed","item":{"type":"agent_message","text":"测试通过"}}
            {"type":"turn.completed","usage":{"input_tokens":500,"cached_input_tokens":100,"output_tokens":40}}
            """
            let data = try await Runner.run("/bin/cat",args:[],input:json,directory:"/tmp",timeout:2)
            return try Runner.parse(r,output:data,rates:Rates(input:2,cached:1,output:10))
        })
        fixture.directory = "/tmp"
        fixture.compose(.codex)
        fixture.draft = "本地测试"
        fixture.requestConfirmation()
        precondition(!fixture.busy && fixture.records.isEmpty && fixture.page == .tasks)
        let rejected = fixture.pending!.id
        fixture.reject(rejected)
        precondition(fixture.pending == nil && fixture.records.isEmpty && !fixture.busy)
        fixture.compose(.codex)
        fixture.draft = "本地测试"
        fixture.requestConfirmation()
        fixture.approve(rejected)
        precondition(fixture.records.isEmpty && !fixture.busy)
        let pendingID = fixture.pending!.id
        fixture.compose(.claude)
        fixture.directory = "/"
        fixture.approve(pendingID)
        fixture.approve(pendingID)
        precondition(fixture.pending == nil && fixture.records.first?.directory == "/tmp")
        print("PASS · 待确认不计费、拒绝、仅授权原任务一次")
        fixture.draft = "重复"
        fixture.send()
        precondition(fixture.busy && fixture.records.count == 1)
        fixture.requestConfirmation()
        let next = fixture.pending!.id
        fixture.approve(next)
        precondition(fixture.pending?.id == next && fixture.records.count == 1)
        fixture.reject(next)
        for _ in 0..<100 where fixture.busy { try await Task.sleep(for:.milliseconds(30)) }
        precondition(fixture.records.first?.reply == "测试通过" && fixture.records.first?.state == .success)
        precondition(Summary(fixture.records,days:1).tokens == 540)
        precondition(fixture.records[0].cost == 0.0013)
        let isolated = Store(testing:true)
        let synced = await fixture.refreshLocal()
        precondition(!synced && isolated.usageRecords.isEmpty)
        var imported = Record(agent:.codex, prompt:"", directory:"")
        imported.state = .success
        imported.usage = Usage(input: 20,output: 10)
        imported.cost = 0.001
        fixture.localUsage = [imported]
        precondition(fixture.records.count == 1 && fixture.usageRecords.count == 2)
        precondition(Summary(fixture.usageRecords, days:1).tokens == 570)
        fixture.includeLocal = false
        precondition(fixture.usageRecords.count == 1 && fixture.records[0].prompt == "本地测试")
        print("PASS · Codex 用量合并、任务历史隔离和仅工作台筛选")
        print("PASS · 本地子进程模拟发送、结果回填、防重、计费与汇总")
        store.compose(.codex)
        store.openHistory()
        store.openRecord(Record(agent:.claude,prompt:"另一个任务",directory:"/tmp"))
        store.back(); store.back()
        precondition(store.page == .task && store.agent == .codex && store.draft == "本地测试")
        print("PASS · 页面跳转、单选、空任务拦截")
        let direct = Store(testing:true,operation:{ record,_ in
            try await Task.sleep(for:.seconds(10))
            return record
        })
        direct.directory = "/tmp"
        direct.compose(.codex)
        direct.draft = "验证停止"
        direct.send()
        precondition(direct.busy && direct.page == .tasks && direct.running?.prompt == "验证停止")
        direct.stop()
        for _ in 0..<100 where direct.busy { try await Task.sleep(for:.milliseconds(20)) }
        precondition(!direct.busy && direct.running == nil && direct.records.first?.state == .stopped)
        print("PASS · 直接发送、任务中心运行状态与手动停止")
        let a = Record(agent:.codex,prompt:"",directory:"/one/shared")
        var b = Record(agent:.codex,prompt:"",directory:"/two/shared")
        b.model = "model-1"
        b.usage = Usage(input:30,output:12)
        var c = Record(agent:.deepseek,prompt:"",directory:"/one/shared")
        c.usage = Usage(input:11,output:2)
        let entries = [a,b,c,Record(agent:.codex,prompt:"",directory:"")]
        let projects = UsageGroup.rows(entries, by:.project)
        precondition(projects.count == 3 && projects.first?.tokens == 42)
        precondition(projects.first(where:{$0.title=="未归属"})?.count == 2)
        precondition(UsageGroup.rows(entries,by:.model).first?.title == "model-1")
        print("PASS · 同名项目隔离、仅文本与缺少目录的记录未归属、模型排序")
        let sizing = Store(testing:true)
        for page in [Page.overview, .tasks, .usage, .projects, .detail, .settings, .task] {
            sizing.page = page
            let host = NSHostingView(rootView:IslandRoot(store:sizing))
            let size = host.fittingSize
            precondition(size.width == IslandSize.width && size.height == 706, "面板布局溢出")
        }
        sizing.setExpanded(false)
        precondition(!sizing.expanded && !sizing.canvasExpanded)
        sizing.setExpanded(true)
        precondition(sizing.expanded && sizing.canvasExpanded && sizing.page == .task)
        for span in [7,30] {
            sizing.page = .overview
            sizing.trendDays = span
            let host = NSHostingView(rootView:IslandRoot(store:sizing))
            precondition(host.fittingSize == CGSize(width:612,height:706))
        }
        print("PASS · 五个导航页、用量详情、新建任务、收起与展开、趋势周期统一尺寸")
    }
}
