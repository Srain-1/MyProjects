import Foundation
@main struct LayoutTests {
 static func main() {
    for size in [CGSize(width: 800,height: 600), CGSize(width: 2560,height: 1600)] {
        let scale = IslandSize.scale(size, notch: 34)
        precondition(scale > 0 && scale <= 1 && scale * IslandSize.width <= size.width && scale * IslandSize.height + 34 < size.height)
    }
    precondition(shortNumber(nil) == "—" && shortNumber(1620000) == "1.62M")
    precondition(money(nil) == "—" && money(0.001) != money(0))
    print("PASS · 小屏、刘海、金额和数量格式")
 }
}
