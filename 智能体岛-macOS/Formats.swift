import Foundation

extension Summary {
    var costLabel: String {
        guard let knownCost else { return "—" }
        return (cost == nil ? "≥" : "") + money(knownCost)
    }
    func tokenLabel(_ key: KeyPath<Usage,Int> = \.total) -> String {
        guard let knownUsage else { return "—" }
        return (tokens == nil ? "≥" : "") + shortNumber(knownUsage[keyPath:key])
    }
}
