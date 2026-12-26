import AppKit
// Draw the app's own filled quota meter at each macOS icon size.
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for side in [16,32,128,256,512] {
    for scale in [1,2] {
        let s = side * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:s,pixelsHigh:s,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep:rep)!
        NSGraphicsContext.current = ctx
        ctx.cgContext.scaleBy(x:CGFloat(s)/1024,y:CGFloat(s)/1024)
        let tile = NSBezierPath(roundedRect:NSRect(x:90,y:90,width:844,height:844),xRadius:200,yRadius:200)
        NSGradient(starting:NSColor(calibratedWhite:0.045,alpha:1),ending:NSColor(calibratedWhite:0.235,alpha:1))!.draw(in:tile,angle:90)
        NSColor.white.withAlphaComponent(0.22).setStroke()
        tile.lineWidth = 6
        tile.stroke()
        for (i,h) in [180,290,424].enumerated() {
            let bar = NSBezierPath(roundedRect:NSRect(x:267+i*188,y:300,width:114,height:h),xRadius:56,yRadius:56)
            (i == 2 ? NSColor(calibratedRed:0.16,green:0.96,blue:0.33,alpha:1):NSColor.white).setFill()
            bar.fill()
        }
        ctx.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(side)x\(side)" + (scale == 2 ? "@2x" : "") + ".png"
        try rep.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name))
    }
}
