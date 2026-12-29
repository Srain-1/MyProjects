import SwiftUI

struct TrendCard: View {
    let records: [Record]
    let now: Date
    @Binding var days: Int
    var showsPeriodPicker = true
    @State private var focus: Int?
    private let blue = Color(red:0.31,green:0.76,blue:1)
    private let silver = Color.white.opacity(0.58)
    private var currentName: String { days == 1 ? "今天" : "近 \(days) 天" }
    private var previousName: String { days == 1 ? "昨天" : "前 \(days) 天" }

    private func stamp(_ index:Int, in series:TokenTrend) -> String {
        if days == 1 { return String(format:"%02d:00",index) }
        let date = Calendar.current.date(byAdding:.day,value:index,to:series.first)!
        return "\(Calendar.current.component(.month,from:date))/\(Calendar.current.component(.day,from:date))"
    }

    private func changeLabel(_ delta:Double?) -> String {
        guard let delta else { return "暂无可比数据" }
        let prefix = days == 1 ? "较昨日同期" : "较上期同期"
        if abs(delta) < 0.05 { return prefix + "持平" }
        return prefix + (delta > 0 ? " ↑ " : " ↓ ") + abs(delta).formatted(.number.precision(.fractionLength(0...1))) + "%"
    }

    var body: some View {
        let series = TokenTrend(records,days:days,now:now)
        let index = focus.flatMap { series.current.indices.contains($0) ? $0 : nil }
        VStack(spacing:8) {
            HStack(spacing:10) {
                Text("Token 趋势").font(.system(size:16,weight:.semibold))
                Spacer()
                if showsPeriodPicker {
                    HStack(spacing:0) {
                        ForEach([1,7,30],id:\.self) { period in
                            Button {
                                focus = nil
                                days = period
                            } label: {
                                Text(period == 1 ? "今日" : "\(period) 天")
                                    .font(.system(size:12,weight:days == period ? .semibold : .regular))
                                    .frame(width:51,height:24)
                                    .background { if period == days { Color.clear.modifier(Chip(selected:true)) } }
                                    .contentShape(Capsule())
                            }.accessibilityAddTraits(period == days ? .isSelected : [])
                        }
                    }.padding(2).background(.black.opacity(0.16),in:Capsule())
                } else {
                    Text(currentName).font(.callout).foregroundStyle(.secondary)
                }
            }
            HStack(spacing:7) {
                if let index { Text(stamp(index,in:series)).fontWeight(.semibold) }
                Capsule().fill(blue).frame(width:15,height:2.5)
                Text(currentName + (index.map { " " + shortNumber(series.current[$0]) } ?? ""))
                HStack(spacing:3) {
                    ForEach(0..<3,id:\.self) { _ in Capsule().fill(silver).frame(width:4,height:2) }
                }.padding(.leading,6)
                Text(previousName + (index.map { " " + shortNumber(series.previous[$0]) } ?? ""))
                Spacer()
                Text(changeLabel(series.change)).help("对比截至当前时刻的 Token 总量。虚线显示完整上期，缺失用量不计算增减。")
            }.font(.system(size:12)).monospacedDigit().foregroundStyle(.white.opacity(0.84)).lineLimit(1).minimumScaleFactor(0.75)
            if series.isEmpty {
                VStack(spacing:9) {
                    Image(systemName:"chart.xyaxis.line").font(.system(size:23))
                    Text("所选时段暂无调用记录").font(.callout)
                }.frame(maxWidth:.infinity,maxHeight:.infinity).foregroundStyle(.secondary)
            } else {
                plot(series,index:index)
            }
        }
        .padding(.horizontal,17).padding(.vertical,14).frame(maxWidth:.infinity,maxHeight:.infinity)
        .islandCard()
        .onChange(of:days) { focus = nil }
    }

    private func plot(_ series:TokenTrend,index:Int?) -> some View {
        let peak = Double(max(1,(series.current + series.previous).compactMap { $0 }.max() ?? 0))
        let last = series.current.count - 1
        let ticks = days == 1 ? [0,4,8,12,16,20,23] : days == 7 ? Array(0...6) : [0,5,10,15,20,25,29]
        return GeometryReader { proxy in
            let width = proxy.size.width - 59
            let height = proxy.size.height - 34
            let step = width / CGFloat(last)
            Canvas { context, _ in
                context.translateBy(x:5,y:8)
                for row in 0...2 {
                    let y = height * CGFloat(row) / 2
                    var path = Path()
                    path.move(to:CGPoint(x:0,y:y))
                    path.addLine(to:CGPoint(x:width,y:y))
                    context.stroke(path,with:.color(.white.opacity(row == 2 ? 0.19 : 0.11)),lineWidth:0.7)
                    let value = Int(exactly:(peak * (1 - Double(row)/2)).rounded()) ?? Int.max
                    context.draw(Text(shortNumber(value)).font(.system(size:10)).foregroundColor(.white.opacity(0.68)),
                                 at:CGPoint(x:width+10,y:y),anchor:.leading)
                }
                for i in ticks {
                    let label = days == 1 ? "\(i)时" : stamp(i,in:series)
                    context.draw(Text(label).font(.system(size:10.5)).foregroundColor(.white.opacity(0.70)),
                                 at:CGPoint(x:step*CGFloat(i),y:height+17),anchor:i == 0 ? .leading : i == last ? .trailing : .center)
                }
                if let index {
                    let x = step*CGFloat(index)
                    context.fill(Path(CGRect(x:x,y:0,width:1,height:height)),with:.color(.white.opacity(0.40)))
                }
                for previous in [true,false] {
                    let values = previous ? series.previous : series.current
                    let color = previous ? silver : blue
                    let style = StrokeStyle(lineWidth:previous ? 1.4 : 2.25, lineCap:.round,lineJoin:.round,dash:previous ? [4,5] : [])
                    var path = Path()
                    var first:CGPoint?
                    var end:CGPoint?
                    var markers = [CGPoint]()
                    for i in 0...values.count {
                        guard i < values.count, let value = values[i] else {
                            if let start = first, let finish = end {
                                if finish == start { markers.append(start) }
                                if !previous {
                                    var area = path
                                    area.addLine(to:CGPoint(x:finish.x,y:height))
                                    area.addLine(to:CGPoint(x:start.x,y:height))
                                    area.closeSubpath()
                                    context.fill(area,with:.linearGradient(Gradient(colors:[blue.opacity(0.28),blue.opacity(0.015)]),startPoint:.zero,endPoint:CGPoint(x:0,y:height)))
                                }
                                context.stroke(path,with:.color(color),style:style)
                            }
                            first = nil; end = nil; path = Path()
                            continue
                        }
                        let point = CGPoint(x:step*CGFloat(i), y:height*(1-Double(value)/peak))
                        if let from = end {
                            let mid = (from.x+point.x)/2
                            path.addCurve(to:point,control1:CGPoint(x:mid,y:from.y),control2:CGPoint(x:mid,y:point.y))
                        } else { first = point; path.move(to:point) }
                        end = point
                        if index == i || (index == nil && !previous && i == (days == 1 ? Calendar.current.component(.hour,from:now) : last)) {
                            markers.append(point)
                        }
                    }
                    for p in markers {
                        context.fill(Path(ellipseIn:CGRect(x:p.x-4.5,y:p.y-4.5,width:9,height:9)),with:.color(color))
                        context.fill(Path(ellipseIn:CGRect(x:p.x-2.3,y:p.y-2.3,width:4.6,height:4.6)),with:.color(.white))
                    }
                }
            }.contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let point):
                    let next = min(last,max(0,Int(((point.x - 5) / max(step,1)).rounded())))
                    if next != focus { focus = next }
                case .ended: focus = nil
                }
            }
            .accessibilityElement(children:.ignore)
            .accessibilityLabel("\(currentName) \(shortNumber(series.currentTotal)) Token，\(changeLabel(series.change))")
        }
    }
}
