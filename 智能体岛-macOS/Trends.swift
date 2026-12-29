import Foundation

/// Local wall-clock buckets. A nil bucket is either unknown or in the future.
/// The dashed reference covers the whole previous period. Growth uses matched cutoffs.
struct TokenTrend {
    let current: [Int?]
    let previous: [Int?]
    let currentTotal: Int?
    let change: Double?
    let isEmpty: Bool
    let first: Date

    init(_ records:[Record], days:Int, now:Date, calendar:Calendar = .current) {
        precondition([1,7,30].contains(days))
        let today = calendar.startOfDay(for:now)
        let start = calendar.date(byAdding:.day,value:1-days,to:today)!
        first = start
        let prior = calendar.date(byAdding:.day,value:-days,to:start)!
        let cutoff = calendar.date(byAdding:.day,value:-days,to:now)!
        let count = days == 1 ? 24 : days
        var current = [Int?](repeating:0,count:count)
        var previous = current
        var baseline: Int? = 0, total: Int? = 0
        var any = false
        func sum(_ a:Int?, _ b:Int?) -> Int? {
            guard let a, let b else { return nil }
            let value = a.addingReportingOverflow(b)
            return value.overflow ? nil : value.partialValue
        }
        for row in records where row.date >= prior && row.date <= now {
            any = true
            let recent = row.date >= start
            let i = days == 1 ? calendar.component(.hour,from:row.date) :
                calendar.dateComponents([.day], from:recent ? start : prior, to:calendar.startOfDay(for:row.date)).day!
            guard current.indices.contains(i) else { continue }
            let value = row.usage?.total
            if recent {
                current[i] = sum(current[i],value)
                total = sum(total,value)
            } else {
                previous[i] = sum(previous[i],value)
                if row.date <= cutoff { baseline = sum(baseline,value) }
            }
        }
        if days == 1 {
            for i in (calendar.component(.hour,from:now)+1)..<24 { current[i] = nil }
        }
        self.current = current
        self.previous = previous
        currentTotal = total
        isEmpty = !any
        if let baseline, let total, baseline > 0 {
            change = (Double(total) - Double(baseline)) * 100 / Double(baseline)
        } else { change = nil }
    }
}
