import AppKit
let dest = URL(fileURLWithPath: CommandLine.arguments[1])
for (label, size) in [("16x16",16),("16x16@2x",32),("32x32",32),("32x32@2x",64),("128x128",128),("128x128@2x",256),("256x256",256),("256x256@2x",512),("512x512",512),("512x512@2x",1024)] {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let t = NSAffineTransform(); t.scale(by: CGFloat(size)/128); t.concat()
    NSColor(red: 0.12, green: 0.17, blue: 0.15, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 8,y: 8,width: 112,height: 112), xRadius: 26, yRadius: 26).fill()
    NSColor(red: 0.91, green: 0.93, blue: 0.865, alpha: 1).setFill()
    for (i,h) in [23.0,47,29,63,39].enumerated() {
        if i == 3 { NSColor(red: 0.94,green: 0.55,blue: 0.39,alpha: 1).setFill() }
        else { NSColor(red: 0.91,green: 0.93,blue: 0.865,alpha: 1).setFill() }
        NSBezierPath(roundedRect: NSRect(x: 33+Double(i)*13.4,y: 64-h/2,width: 8.5,height: h), xRadius: 4.2, yRadius: 4.2).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!.write(to: dest.appendingPathComponent("icon_"+label+".png"))
}
