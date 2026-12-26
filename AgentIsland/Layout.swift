import Foundation
enum IslandSize {
    static let width: CGFloat = 612
    static let height: CGFloat = 720
    static func scale(_ size: CGSize, notch: CGFloat) -> CGFloat {
        min(1, (size.width - 8) / width, (size.height - notch - 12) / height)
    }
}
func shortNumber(_ n: Int?) -> String {
    guard let n else { return "—" }
    for (unit, suffix) in [(1_000_000_000,"B"), (1_000_000,"M"), (10_000,"K")] where n >= unit {
        let value = Double(n) / Double(suffix == "K" ? 1000 : unit)
        return value.formatted(.number.precision(.fractionLength(0...2))) + suffix
    }
    return n.formatted(.number)
}
func money(_ n: Double?) -> String {
    guard let n else { return "—" }
    if n > 0 && n < 0.01 { return "<US$0.01" }
    return String(format:"US$%.2f",n)
}
