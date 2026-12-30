import AppKit

/// All sizes share a 22 × 18 design grid, measured from the top left.
/// In the system menu both the indicator and the pulse are negative space, so
/// macOS can recolor the glyph without depending on the desktop wallpaper.
enum IslandMark {
    static let size = CGSize(width:22,height:18)
    static let capsule = CGRect(x:0,y:2,width:22,height:14)
    static let indicator = CGRect(x:16.5,y:7.5,width:3,height:3)
    static let mint = NSColor(srgbRed:0.22,green:0.91,blue:0.62,alpha:1)
    static let menuImage = makeImage(color:false)
    static let brandImage = makeImage(color:true)

    static func pulse() -> CGPath {
        let p = CGMutablePath()
        p.move(to:CGPoint(x:3.2,y:9.45))
        p.addLine(to:CGPoint(x:4.55,y:9.45))
        p.addCurve(to:CGPoint(x:7.55,y:5.6),control1:CGPoint(x:5.95,y:9.45),control2:CGPoint(x:6.1,y:5.6))
        p.addCurve(to:CGPoint(x:10.95,y:12.4),control1:CGPoint(x:9.05,y:5.6),control2:CGPoint(x:9.38,y:12.4))
        p.addCurve(to:CGPoint(x:14.5,y:9),control1:CGPoint(x:12.48,y:12.4),control2:CGPoint(x:12.4,y:9))
        return p.copy(strokingWithWidth:1.85,lineCap:.round,lineJoin:.round,miterLimit:2)
    }

    static func raster(scale:Int,color:Bool) -> NSBitmapImageRep {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:22*scale,pixelsHigh:18*scale,
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
            bytesPerRow:0,bitsPerPixel:0)!
        let ctx = NSGraphicsContext(bitmapImageRep:bitmap)!.cgContext
        ctx.translateBy(x:0,y:CGFloat(18*scale))
        ctx.scaleBy(x:CGFloat(scale),y:-CGFloat(scale))
        ctx.clear(CGRect(origin:.zero,size:size))
        ctx.setFillColor((color ? NSColor.white : NSColor.black).cgColor)
        ctx.addPath(CGPath(roundedRect:capsule,cornerWidth:7,cornerHeight:7,transform:nil))
        ctx.fillPath()
        ctx.setBlendMode(.clear)
        ctx.addPath(pulse())
        ctx.fillPath()
        if color {
            ctx.setBlendMode(.normal)
            ctx.setFillColor(mint.cgColor)
        }
        ctx.fillEllipse(in:indicator)
        bitmap.size = size
        return bitmap
    }

    private static func makeImage(color: Bool) -> NSImage {
        let image = NSImage(size:size)
        for scale in [1,2] { image.addRepresentation(raster(scale:scale,color:color)) }
        image.isTemplate = !color
        image.accessibilityDescription = "智能体岛"
        return image
    }
}
