import Foundation

@main enum AnalyticsTests14 {
    static func main() {
        let cal = Calendar.current
        func day(_ value:Int) -> Date {
            cal.date(from: DateComponents(year:2024,month:2,day:value,hour:0))!
        }
        func sample(_ d:Int,_ amount:Double?) -> Record {
            Record(agent:.codex,prompt:"PRIVATE",directory:"/secret/project",date:day(d),state:.success,
                   reply:"PRIVATE", usage:Usage(input:10,output:90), cost:amount,model:"=cmd,\"A\"")
        }
        let rows = [sample(0,2), sample(1,20), sample(2,30), sample(4,30), sample(6,4)]
        let current = Budget14(records:rows,now:day(5),limit:100)
        precondition(current.summary.count == 3 && current.summary.cost == 80)
        precondition(current.warning != nil && current.forecast == 580)
        precondition(Budget14(records:rows,now:day(5),limit:100,threshold:90).warning == nil)
        precondition(Budget14(records:rows,now:day(5),limit:0).warning == nil)
        let partial = Budget14(records:rows + [sample(3,nil)],now:day(5),limit:70)
        precondition(partial.warning != nil && partial.forecast == nil && partial.summary.knownCost == 80)
        precondition(Budget14(records:rows,now:day(1),limit:100).forecast == nil)
        let report = Analysis14.month(rows,containing:day(29),now:day(5))
        precondition(report.count == 3 && Analysis14.hours(report)[0] == 3)
        let csv = Analysis14.csv(report)
        precondition(csv.contains("'=cmd,\"\"A\"\"") && !csv.contains("PRIVATE") && !csv.contains("secret"))
        precondition(Analysis14.project(report[0]) == "/secret/project")
        let textOnly = Record(agent:.deepseek,prompt:"",directory:"/ignored")
        precondition(Analysis14.project(textOnly).isEmpty)
        print("PASS · 月度预算、月界限、预测、缺失单价与 CSV 隐私")
    }
}
