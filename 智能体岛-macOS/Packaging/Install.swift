import AppKit
let w:CGFloat = 640, h:CGFloat = 390
let logo = NSImage(contentsOfFile:"智能体岛/智能体岛.app/Contents/Resources/Island.icns")!
func rgb(_ r:CGFloat,_ g:CGFloat,_ b:CGFloat) -> NSColor { NSColor(srgbRed:r/255, green:g/255, blue:b/255, alpha:1) }
for k in [1,2] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:640*k,pixelsHigh:390*k,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    bitmap.size=NSSize(width:w,height:h)
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep:bitmap)!
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    func label(_ text:String,_ x:CGFloat,_ top:CGFloat,_ size:CGFloat,_ weight:NSFont.Weight,_ color:NSColor, center:Bool=false){
        let attr:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:size,weight:weight),.foregroundColor:color]
        let dim = (text as NSString).size(withAttributes:attr)
        (text as NSString).draw(at:NSPoint(x:center ? x-dim.width/2 : x,y:h-top-dim.height),withAttributes:attr)
    }
    let bounds=NSRect(x:0,y:0,width:w,height:h)
    NSGradient(colors:[rgb(10,11,15),rgb(25,26,35),rgb(49,51,68)])!.draw(in:bounds,angle:-85)
    for i in 0..<3 {
        let path=NSBezierPath()
        path.move(to:NSPoint(x:350,y:-40-CGFloat(i)*14))
        path.curve(to:NSPoint(x:690,y:125-CGFloat(i)*27),controlPoint1:NSPoint(x:470,y:10-CGFloat(i)*15),controlPoint2:NSPoint(x:580,y:30-CGFloat(i)*25))
        NSColor.white.withAlphaComponent(0.07).setStroke()
        path.lineWidth=1
        path.stroke()
    }
    logo.draw(in:NSRect(x:35,y:h-90,width:62,height:62))
    label("智能体岛",106,33,24,.semibold,.white)
    label("将左侧文件夹拖入右侧的“应用程序”",107,66,14,.regular,rgb(209,211,222))
    let version=NSBezierPath(roundedRect:NSRect(x:523,y:h-73,width:72,height:28),xRadius:14,yRadius:14)
    NSColor.white.withAlphaComponent(0.1).setFill()
    version.fill()
    NSColor.white.withAlphaComponent(0.19).setStroke()
    version.stroke()
    label("V " + CommandLine.arguments[1],559,50,13,.semibold,.white,center:true)
    let card=NSBezierPath(roundedRect:NSRect(x:38,y:80,width:564,height:199),xRadius:25,yRadius:25)
    NSGradient(starting:rgb(57,59,70),ending:rgb(43,45,55))!.draw(in:card,angle:-90)
    NSColor.white.withAlphaComponent(0.18).setStroke()
    card.stroke()
    let arrow=NSBezierPath()
    arrow.move(to:NSPoint(x:288,y:h-196))
    arrow.line(to:NSPoint(x:352,y:h-196))
    arrow.move(to:NSPoint(x:337,y:h-181))
    arrow.line(to:NSPoint(x:352,y:h-196))
    arrow.line(to:NSPoint(x:337,y:h-211))
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.lineWidth=3.5
    NSColor.white.withAlphaComponent(0.83).setStroke()
    arrow.stroke()
    label("安装后打开文件夹中的“智能体岛启动台”",320,335,14,.medium,rgb(225,226,236),center:true)
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using:.png, properties:[:])!.write(to:URL(fileURLWithPath:k == 1 ? "Install.png" : "Install@2x.png"))
}
