import Cocoa
for size in [16, 32, 128, 256, 512] {
    for scale in [1,2] {
        let n = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = graphics
        let c = graphics.cgContext
        c.scaleBy(x: CGFloat(n)/1024, y: CGFloat(n)/1024)
        let tile = NSBezierPath(roundedRect: NSRect(x: 80, y: 80, width: 864, height: 864), xRadius: 198, yRadius: 198)
        let navy = NSColor(srgbRed: 0.04, green: 0.14, blue: 0.43, alpha: 1)
        let blue = NSColor(srgbRed: 0.08, green: 0.60, blue: 0.97, alpha: 1)
        NSGradient(starting: blue, ending: navy)!.draw(in: tile, angle: -65)
        let lens = NSBezierPath(ovalIn: NSRect(x: 227, y: 325, width: 470, height: 470))
        let handle = NSBezierPath()
        handle.move(to: CGPoint(x: 635, y: 387))
        handle.line(to: CGPoint(x: 787, y: 235))
        handle.lineWidth = 106
        handle.lineCapStyle = .round
        NSColor.white.setStroke()
        handle.stroke()
        lens.lineWidth = 61
        lens.stroke()
        let text = "A" as NSString
        let attrs: [NSAttributedString.Key: Any] = [.font:NSFont(name:"Georgia-Bold", size:330) ?? NSFont.boldSystemFont(ofSize:330),
            .foregroundColor:NSColor.white]
        text.draw(at:NSPoint(x:462 - text.size(withAttributes:attrs).width/2, y:365), withAttributes:attrs)
        let line = NSBezierPath()
        line.move(to: CGPoint(x: 321, y: 411))
        line.line(to: CGPoint(x: 603, y: 411))
        line.lineWidth = 28
        line.lineCapStyle = .round
        NSColor(srgbRed:0.32,green:1,blue:0.83,alpha:1).setStroke()
        line.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        let url = URL(fileURLWithPath:"build.noindex/WordLens.iconset/icon_\(size)x\(size)\(suffix).png")
        try bitmap.representation(using: .png, properties: [:])!.write(to:url)
    }
}
