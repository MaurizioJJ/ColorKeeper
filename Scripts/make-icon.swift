// Usage: swift <this file> out.png  -> 1024x1024 PNG app icon.
// Core Graphics / NSBezierPath only: no SF Symbols, no outside artwork.
// Picture: a dark tile, a color wheel ring, and a white padlock that keeps it.
import AppKit

let args = CommandLine.arguments
guard args.count >= 2 else { fputs("usage: swift \(args[0]) out.png\n", stderr); exit(2) }

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let gc = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = gc

/// Apple icon grid: an 824 px body centred on the 1024 px canvas; the margin holds the shadow.
let body = NSRect(x: 100, y: 100, width: 824, height: 824)
let centre = NSPoint(x: 512, y: 512)

/// Continuous-corner "squircle" (superellipse, exponent 5).
func squircle(_ r: NSRect) -> NSBezierPath {
    let path = NSBezierPath()
    for step in 0..<720 {
        let t = CGFloat(step) / 720 * 2 * .pi
        let c = cos(t), s = sin(t)
        let point = NSPoint(x: r.midX + r.width / 2 * (c < 0 ? -1 : 1) * pow(abs(c), 0.4),
                            y: r.midY + r.height / 2 * (s < 0 ? -1 : 1) * pow(abs(s), 0.4))
        if step == 0 { path.move(to: point) } else { path.line(to: point) }
    }
    path.close()
    return path
}

// Tile with a soft drop shadow and a dark gradient.
gc.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowBlurRadius = 28
shadow.shadowOffset = NSSize(width: 0, height: -12)
shadow.shadowColor = NSColor(white: 0, alpha: 0.35)
shadow.set()
NSColor.black.setFill()
squircle(body).fill()
gc.restoreGraphicsState()
gc.saveGraphicsState()
squircle(body).addClip()
NSGradient(colors: [NSColor(srgbRed: 0.17, green: 0.18, blue: 0.24, alpha: 1),
                    NSColor(srgbRed: 0.05, green: 0.05, blue: 0.09, alpha: 1)])!.draw(in: body, angle: -90)
gc.restoreGraphicsState()

// Color wheel ring: 36 hue segments.
let segments = 36
for index in 0..<segments {
    let start = CGFloat(index) / CGFloat(segments) * 360 + 90
    let ring = NSBezierPath()
    ring.appendArc(withCenter: centre, radius: 300, startAngle: start, endAngle: start + 360 / CGFloat(segments) + 0.6)
    ring.lineWidth = 92
    NSColor(hue: CGFloat(index) / CGFloat(segments), saturation: 0.85, brightness: 0.98, alpha: 1).setStroke()
    ring.stroke()
}

// White padlock in the middle.
NSColor.white.setFill()
NSBezierPath(roundedRect: NSRect(x: 412, y: 380, width: 200, height: 160), xRadius: 28, yRadius: 28).fill()
let shackle = NSBezierPath()
shackle.appendArc(withCenter: NSPoint(x: 512, y: 560), radius: 62, startAngle: 0, endAngle: 180)
shackle.move(to: NSPoint(x: 450, y: 560)); shackle.line(to: NSPoint(x: 450, y: 530))
shackle.move(to: NSPoint(x: 574, y: 560)); shackle.line(to: NSPoint(x: 574, y: 530))
shackle.lineWidth = 34
shackle.lineCapStyle = .round
NSColor.white.setStroke()
shackle.stroke()
NSColor(srgbRed: 0.08, green: 0.08, blue: 0.12, alpha: 1).setFill()
NSBezierPath(ovalIn: NSRect(x: 492, y: 448, width: 40, height: 40)).fill()

gc.flushGraphics()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[1]))
