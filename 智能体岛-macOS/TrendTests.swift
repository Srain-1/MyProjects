import Foundation

@main struct TrendTests {
    static func main() {
        var calendar = Calendar(identifier:.gregorian)
        calendar.timeZone = TimeZone(identifier:"America/Los_Angeles")!
        let now = calendar.date(from:DateComponents(year:2026,month:3,day:9,hour:10,minute:23))!
        func item(_ day:Int, _ hour:Int, _ amount:Int?, minute:Int = 0) -> Record {
            let shifted = calendar.date(byAdding:.day,value:day,to:now)!
            let time = calendar.date(bySettingHour:hour,minute:minute,second:0,of:shifted)!
            var record = Record(agent:.codex,prompt:"",directory:"",date:time)
            record.usage = amount.map { Usage(input:$0,output:0) }
            return record
        }
        let records = [item(0,0,5),item(0,10,7),item(0,10,400,minute:24),item(0,17,99),
                       item(-1,10,10),item(-1,10,300,minute:25),item(-1,21,16)]
        let today = TokenTrend(records,days:1,now:now,calendar:calendar)
        precondition(today.current.count == 24 && today.current[10] == 7 && today.current[11] == nil)
        precondition(today.previous[10] == 310 && today.previous[21] == 16)
        precondition(today.change == 20 && today.currentTotal == 12)
        for days in [7,30] {
            let data = [item(1-days,0,4),item(0,10,2),item(-days,7,12),item(-days,14,1),item(-2*days,3,350)]
            let period = TokenTrend(data,days:days,now:now,calendar:calendar)
            precondition(period.current.count == days && period.current[0] == 4 && period.current[days-1] == 2)
            precondition(period.previous[days-1] == 13 && period.change == -50)
        }
        let partial = TokenTrend(records+[item(0,10,nil)],days:1,now:now,calendar:calendar)
        precondition(partial.change == nil && partial.current[10] == nil && partial.current[0] == 5)
        let zero = TokenTrend([item(0,6,61)],days:1,now:now,calendar:calendar)
        precondition(zero.change == nil && zero.current[0] == 0)
        let empty = TokenTrend([],days:30,now:now,calendar:calendar)
        precondition(empty.isEmpty && empty.change == nil)
        print("PASS · 小时趋势、夏令时、昨日同期、7/30 天、未来与缺失用量")
    }
}
