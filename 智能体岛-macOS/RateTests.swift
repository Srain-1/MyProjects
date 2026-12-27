import Foundation
@main struct RateTests {
    static func main() {
        let regular = Rates(input:2,output:10)
        let bad = Usage(input:30,output:2,cached:100)
        guard bad.cost(regular) == nil, Usage(input:1,output:1,cached:1).cost(regular) == nil,
              Usage(input:30,output:2).cost(regular) != nil else {
            print("FAIL · 无缓存单价、缓存越界");exit(1)
        }
        print("PASS · 缓存计价边界")
    }
}
