import AppKit

@main enum AppIcon {
    // Shared with the menu-bar glyph. A larger canvas adds an enamel face,
    // a machined rim, and a glass status light around the same silhouette.
    private static func draw(_ c: CGContext, pixels: Int) {
        let rgb = CGColorSpace(name:CGColorSpace.sRGB)!
        func color(_ hex:Int, _ alpha:CGFloat = 1) -> CGColor {
            let channels = [16,8,0].map { CGFloat((hex >> $0) & 255)/255 } + [alpha]
            return CGColor(colorSpace:rgb,components:channels)!
        }
        func wash(_ shape:CGPath, _ colors:[CGColor], _ from:CGPoint, _ to:CGPoint) {
            let gradient = CGGradient(colorsSpace:rgb,colors:colors as CFArray,locations:nil)!
            c.saveGState()
            c.addPath(shape)
            c.clip()
            c.drawLinearGradient(gradient,start:from,end:to,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
            c.restoreGState()
        }
        func fill(_ path:CGPath, _ ink:CGColor, blur:CGFloat = 0, offset:CGFloat = 0) {
            c.saveGState()
            if blur > 0 {
                c.setShadow(offset:CGSize(width:0,height:-offset),blur:blur,color:color(0x01060B,0.65))
            }
            c.setFillColor(ink)
            c.addPath(path)
            c.fillPath()
            c.restoreGState()
        }
        func rounded(_ rect:CGRect,_ r:CGFloat) -> CGPath {
            CGPath(roundedRect:rect,cornerWidth:r,cornerHeight:r,transform:nil)
        }
        let k = CGFloat(pixels)/1024
        c.translateBy(x:0,y:CGFloat(pixels))
        c.scaleBy(x:k,y:-k)
        let rect = CGRect(x:90,y:90,width:844,height:844)
        let tile = rounded(rect,195)
        fill(tile,color(0x080C10),blur:23*k,offset:12*k)
        wash(tile,[color(0x999FA7),color(0x2C3238),color(0x090C0E),color(0x586069)],
             CGPoint(x:440,y:78),CGPoint(x:586,y:950))
        let face = rounded(rect.insetBy(dx:6,dy:6),190)
        wash(face,[color(0x394045),color(0x191E23),color(0x0C1014),color(0x1D242B)],
             CGPoint(x:325,y:90),CGPoint(x:624,y:939))
        c.saveGState()
        c.addPath(face)
        c.clip()
        let glow = CGGradient(colorsSpace:rgb,colors:[color(0xBDEFE0,0.15),color(0xBDEFE0,0)] as CFArray,locations:nil)!
        let origin = CGPoint(x:211,y:95)
        c.drawRadialGradient(glow,startCenter:origin,startRadius:0,endCenter:origin,endRadius:522,options:[])
        c.restoreGState()

        let m: CGFloat = pixels <= 32 ? 31 : 29
        c.translateBy(x:512 - 11*m,y:512 - 9*m)
        c.scaleBy(x:m,y:m)
        let bounds = IslandMark.capsule
        let pill = rounded(bounds,7)
        fill(pill,color(0x0B1118),blur:42*k,offset:29*k)
        wash(pill,[color(0xFFFFFF),color(0xE9F2F5),color(0x9AAABA)],
             CGPoint(x:10,y:2),CGPoint(x:12,y:16))
        let enamel = rounded(bounds.insetBy(dx:0.15,dy:0.17),6.83)
        wash(enamel,[color(0xFCFEFF),color(0xF3F7FB),color(0xD4E1E8)],
             CGPoint(x:10,y:2),CGPoint(x:12,y:16))
        c.saveGState()
        c.translateBy(x:0,y:0.09)
        fill(IslandMark.pulse(),color(0xFFFFFF,0.8))
        c.restoreGState()
        wash(IslandMark.pulse(),[color(0x090F14),color(0x253036)],CGPoint(x:11,y:5),CGPoint(x:11,y:13))
        let indicator = IslandMark.indicator
        fill(CGPath(ellipseIn:indicator.insetBy(dx:-0.12,dy:-0.12),transform:nil),color(0x008F65,0.28))
        wash(CGPath(ellipseIn:indicator,transform:nil),[color(0x52F6BA),color(0x12D593),color(0x00AD79)],
             CGPoint(x:indicator.midX-0.5,y:indicator.minY),CGPoint(x:indicator.midX+0.5,y:indicator.maxY))
    }

    static func main() throws {
        let folder = URL(fileURLWithPath:CommandLine.arguments[1])
        for side in [16,32,128,256,512] {
            for scale in [1,2] {
                let s = side * scale
                let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:s,pixelsHigh:s,bitsPerSample:8,
                    samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
                let ctx = NSGraphicsContext(bitmapImageRep:rep)!
                draw(ctx.cgContext,pixels:s)
                ctx.flushGraphics()
                let name = "icon_\(side)x\(side)" + (scale == 2 ? "@2x" : "") + ".png"
                try rep.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name))
            }
        }
    }
}
