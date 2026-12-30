import AppKit

@main enum MarkTests {
    static func main() {
        let image = IslandMark.menuImage
        precondition(image.isTemplate && image.size == NSSize(width:22,height:18))
        for scale in [1,2] {
            let bitmap = IslandMark.raster(scale: scale, color: false)
            precondition(bitmap.pixelsWide == 22*scale && bitmap.pixelsHigh == 18*scale)
            func alpha(_ x:Int, _ y:Int) -> CGFloat {
                bitmap.colorAt(x:x*scale, y:y*scale)!.alphaComponent
            }
            precondition(alpha(0,0) == 0 && alpha(21,17) == 0)
            precondition(alpha(10,3) > 0.8 && alpha(11,14) > 0.8)
            precondition(alpha(18,9) < 0.25, "状态圆点应透出桌面")
            precondition(alpha(7,5) < 0.4, "波形在小尺寸下应清晰")
            precondition(IslandMark.raster(scale:scale,color:true).colorAt(x:18*scale,y:9*scale)!.greenComponent > 0.75)
        }
        print("PASS · 单菜单栏入口、浅深色模板、1× 与 2× 透明度和波形")
    }
}
