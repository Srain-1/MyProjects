import SwiftUI

enum QuotaLevel {
    case normal, low, critical
    init(remaining:Int, warningThreshold:Int = 20) {
        let lowAt = warningThreshold > 0 ? warningThreshold : 20
        self = remaining <= 5 ? .critical : remaining <= lowAt ? .low : .normal
    }
    var color:Color {
        switch self {
        case .normal: return Color(red:0.26, green:0.91, blue:0.53)
        case .low: return Color(red:1,green:0.70,blue:0.22)
        case .critical: return Color(red:1,green:0.35,blue:0.35)
        }
    }
}

struct IslandGlass: View {
    @AppStorage("islandTone") private var tone = 0
    @AppStorage("islandOpacity") private var density = 0.32
    private var tint: Color {
        switch tone {
        case 1: return Color(red:0.025,green:0.15,blue:0.235)
        case 2: return Color(red:0.19,green:0.14,blue:0.105)
        default: return Color(red:0.04,green:0.05,blue:0.075)
        }
    }
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var body: some View {
        ZStack {
            if opaque {
                Color(white:0.11)
            } else {
                Smoke().opacity(0.72)
                // The desktop shows through the blur. Keep a dark veil even over white windows.
                tint.opacity(density)
                LinearGradient(stops:[
                    .init(color:.black.opacity(0.87), location:0),
                    .init(color:.black.opacity(0.38), location:0.20),
                    .init(color:Color(red:0.065,green:0.07,blue:0.095).opacity(0.30),location:0.71),
                    .init(color:Color(white:0.26).opacity(0.24),location:1)
                ],startPoint:.top,endPoint:.bottom)
            }
        }.allowsHitTesting(false)
    }
}

struct IslandCard: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    func body(content:Content) -> some View {
        let shape = RoundedRectangle(cornerRadius:21,style:.continuous)
        content.background {
            shape.fill(opaque ? Color(white:0.16) : Color(white:0.045).opacity(0.34))
                .overlay(shape.fill(LinearGradient(colors:[.white.opacity(0.102),.white.opacity(0.035),.white.opacity(0.062)],
                                                  startPoint:.topLeading,endPoint:.bottomTrailing)))
                .overlay(shape.strokeBorder(LinearGradient(colors:[.white.opacity(0.30),.white.opacity(0.06),.white.opacity(0.14)],
                                                            startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.8))
                .shadow(color:.black.opacity(0.09),radius:6,y:3)
        }
    }
}

extension View {
    func islandCard() -> some View { modifier(IslandCard()) }
}

struct Chip: ViewModifier {
    var selected = false
    @Environment(\.accessibilityReduceTransparency) private var opaque
    func body(content:Content) -> some View {
        content.background {
            if #available(macOS 26,*), selected, !opaque {
                Capsule().fill(.white.opacity(0.16))
                    .background { Color.clear.glassEffect(.regular.tint(.white.opacity(0.08)),in:Capsule()) }
                    .overlay(Capsule().strokeBorder(.white.opacity(0.19),lineWidth:0.75))
            } else {
                Capsule().fill(.white.opacity(selected ? 0.24 : 0.082))
                    .overlay(Capsule().strokeBorder(LinearGradient(colors:[.white.opacity(0.24),.white.opacity(0.05),.white.opacity(0.13)],startPoint:.top,endPoint:.bottom),lineWidth:0.8))
            }
        }
    }
}
