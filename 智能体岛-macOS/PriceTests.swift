import Foundation
@main struct PriceTests {
    static func main() {
        let usage = Usage(input: 1000, output:100, cached: 500)
        precondition(CodexPricing.estimate(usage,model:"custom") == nil)
        precondition(abs(CodexPricing.estimate(usage,model:"gpt-6.3-astra")! - 0.0082) < 1e-9)
        precondition(abs(CodexPricing.estimate(usage,model:"gpt-6.2-astra")! - 0.0082) < 1e-9)
        precondition(abs(CodexPricing.estimate(usage,model:"gpt-6.2-sol")! - 0.00205) < 1e-9)
        let boundary = Usage(input:272000, output:0)
        let long = Usage(input:272001, output:1000)
        precondition(CodexPricing.estimate(boundary,model:"gpt-6.2-sol") == 0.544)
        precondition(abs(CodexPricing.estimate(long, model:"gpt-6.2-sol")! - 1.103004) < 1e-9)
        print("PASS · Codex 缓存、长上下文和未知模型估算")
    }
}
