// Draws the app icon: two stacked screens, the upper one looking back with an eye.
// Usage: swift scripts/make-icon.swift <out.png> [size]
import AppKit

let out = CommandLine.arguments[1]
let size = CommandLine.arguments.count > 2 ? CGFloat(Double(CommandLine.arguments[2])!) : 1024
let s = size / 1024  // everything below is laid out on a 1024 grid

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x * s, y: y * s, width: w * s, height: h * s) }
func color(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: a)
}
func gradient(_ path: NSBezierPath, _ colors: [NSColor], angle: CGFloat) {
    NSGradient(colors: colors)!.draw(in: path, angle: angle)
}

// macOS-style rounded square with a soft drop shadow
let tile = NSBezierPath(roundedRect: rect(100, 100, 824, 824), xRadius: 185 * s, yRadius: 185 * s)
NSGraphicsContext.saveGraphicsState()
let drop = NSShadow()
drop.shadowColor = color(0x000000, 0.35)
drop.shadowOffset = NSSize(width: 0, height: -12 * s)
drop.shadowBlurRadius = 28 * s
drop.set()
color(0x3B2A8F).setFill()
tile.fill()
NSGraphicsContext.restoreGraphicsState()
gradient(tile, [color(0x2A1F6E), color(0x5B3FD6), color(0x8A6BFF)], angle: 70)

// faint glow behind the upper screen
NSGraphicsContext.saveGraphicsState()
tile.addClip()
let glow = NSGradient(colors: [color(0xFFFFFF, 0.22), color(0xFFFFFF, 0)])!
glow.draw(fromCenter: CGPoint(x: 512 * s, y: 640 * s), radius: 0, toCenter: CGPoint(x: 512 * s, y: 640 * s), radius: 420 * s, options: [])
NSGraphicsContext.restoreGraphicsState()

func screen(_ r: CGRect, bezel: NSColor, glass: [NSColor]) {
    NSGraphicsContext.saveGraphicsState()
    let sh = NSShadow()
    sh.shadowColor = color(0x000000, 0.3)
    sh.shadowOffset = NSSize(width: 0, height: -8 * s)
    sh.shadowBlurRadius = 18 * s
    sh.set()
    bezel.setFill()
    NSBezierPath(roundedRect: r, xRadius: 34 * s, yRadius: 34 * s).fill()
    NSGraphicsContext.restoreGraphicsState()
    let inner = r.insetBy(dx: 18 * s, dy: 18 * s)
    gradient(NSBezierPath(roundedRect: inner, xRadius: 20 * s, yRadius: 20 * s), glass, angle: -90)
}

// lower screen: smaller, dimmer — the one you just looked away from
screen(rect(322, 166, 380, 222), bezel: color(0xE9E4FF, 0.85), glass: [color(0x3E3480), color(0x2C2560)])
// upper screen: the one you're looking at
let top = rect(212, 452, 600, 360)
screen(top, bezel: color(0xFFFFFF), glass: [color(0xF4F1FF), color(0xD9D1FF)])

// the eye, centred on the upper screen
let c = CGPoint(x: top.midX, y: top.midY)
let ew: CGFloat = 330 * s, eh: CGFloat = 190 * s
let almond = NSBezierPath()
almond.move(to: CGPoint(x: c.x - ew / 2, y: c.y))
almond.curve(to: CGPoint(x: c.x + ew / 2, y: c.y), controlPoint1: CGPoint(x: c.x - ew / 4, y: c.y + eh * 0.78),
             controlPoint2: CGPoint(x: c.x + ew / 4, y: c.y + eh * 0.78))
almond.curve(to: CGPoint(x: c.x - ew / 2, y: c.y), controlPoint1: CGPoint(x: c.x + ew / 4, y: c.y - eh * 0.78),
             controlPoint2: CGPoint(x: c.x - ew / 4, y: c.y - eh * 0.78))
almond.close()
color(0xFFFFFF).setFill()
almond.fill()
color(0x2A1F6E).setStroke()
almond.lineWidth = 14 * s
almond.stroke()

NSGraphicsContext.saveGraphicsState()
almond.addClip()
let iris = NSBezierPath(ovalIn: CGRect(x: c.x - 72 * s, y: c.y - 72 * s, width: 144 * s, height: 144 * s))
gradient(iris, [color(0x7C5CFF), color(0x3B2A8F)], angle: -60)
color(0x140F33).setFill()
NSBezierPath(ovalIn: CGRect(x: c.x - 34 * s, y: c.y - 34 * s, width: 68 * s, height: 68 * s)).fill()
color(0xFFFFFF, 0.95).setFill()
NSBezierPath(ovalIn: CGRect(x: c.x + 10 * s, y: c.y + 18 * s, width: 30 * s, height: 30 * s)).fill()
NSGraphicsContext.restoreGraphicsState()

// small chevron between the screens: up and down
let chev = NSBezierPath()
chev.move(to: CGPoint(x: 486 * s, y: 410 * s))
chev.line(to: CGPoint(x: 512 * s, y: 430 * s))
chev.line(to: CGPoint(x: 538 * s, y: 410 * s))
chev.lineWidth = 12 * s
chev.lineCapStyle = .round
chev.lineJoinStyle = .round
color(0xFFFFFF, 0.9).setStroke()
chev.stroke()

try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
