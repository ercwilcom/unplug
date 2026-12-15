// Draws the app icon: a macOS-grid squircle with an eject glyph drawn from paths (no SF Symbols,
// whose licence excludes app icons).
//
//   swift scripts/icon.swift <blue|graphite|green> <out.png> [size]
import AppKit

struct Palette {
    let top: NSColor
    let bottom: NSColor
    let glyphTop: NSColor
    let glyphBottom: NSColor
}

func hex(_ value: UInt32) -> NSColor {
    NSColor(
        srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
        green: CGFloat((value >> 8) & 0xFF) / 255,
        blue: CGFloat(value & 0xFF) / 255,
        alpha: 1
    )
}

let palettes: [String: Palette] = [
    "blue": Palette(top: hex(0x5AB0FF), bottom: hex(0x1A5FE6), glyphTop: .white, glyphBottom: hex(0xE6F0FF)),
    "graphite": Palette(top: hex(0x474B53), bottom: hex(0x1B1D21), glyphTop: hex(0xFFB547), glyphBottom: hex(0xFF7A1A)),
    "green": Palette(top: hex(0x5EDB7C), bottom: hex(0x1E9E48), glyphTop: .white, glyphBottom: hex(0xE8FFF0))
]

let canvas: CGFloat = 1024

func tilePath() -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
}

/// The triangle is stroked with round joins to soften its corners; the bar is a plain rounded rect.
func triangle() -> NSBezierPath {
    let path = NSBezierPath()
    path.move(to: NSPoint(x: 512, y: 742))
    path.line(to: NSPoint(x: 733, y: 498))
    path.line(to: NSPoint(x: 291, y: 498))
    path.close()
    path.lineJoinStyle = .round
    path.lineWidth = 44
    return path
}

func bar() -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: 269, y: 330, width: 486, height: 92), xRadius: 30, yRadius: 30)
}

/// Paints the glyph's shape in one colour, then the gradient over exactly that shape.
func drawGlyph(_ palette: Palette, in context: CGContext) {
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    shadow.shadowOffset = NSSize(width: 0, height: -6)
    shadow.shadowBlurRadius = 14
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    NSColor.white.set()
    triangle().fill()
    triangle().stroke()
    bar().fill()
    NSGraphicsContext.current?.compositingOperation = .sourceAtop
    let all = NSBezierPath(rect: NSRect(x: 0, y: 0, width: canvas, height: canvas))
    NSGradient(starting: palette.glyphTop, ending: palette.glyphBottom)?.draw(in: all, angle: -90)
    context.endTransparencyLayer()
    NSGraphicsContext.restoreGraphicsState()
}

func draw(_ palette: Palette, in context: CGContext) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowOffset = NSSize(width: 0, height: -12)
    shadow.shadowBlurRadius = 24
    shadow.set()
    palette.bottom.setFill()
    tilePath().fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGradient(starting: palette.top, ending: palette.bottom)?.draw(in: tilePath(), angle: -90)
    NSColor.white.withAlphaComponent(0.18).setStroke()
    let rim = tilePath()
    rim.lineWidth = 3
    rim.stroke()

    drawGlyph(palette, in: context)
}

func render(_ palette: Palette, size: Int) -> Data? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: rep) else {
        return nil
    }
    NSGraphicsContext.current = context
    let scale = CGFloat(size) / canvas
    context.cgContext.scaleBy(x: scale, y: scale)
    draw(palette, in: context.cgContext)
    context.flushGraphics()
    return rep.representation(using: .png, properties: [:])
}

let args = CommandLine.arguments
guard args.count >= 3, let palette = palettes[args[1]] else {
    FileHandle.standardError.write(Data("usage: icon.swift <blue|graphite|green> <out.png> [size]\n".utf8))
    exit(2)
}
let size = args.count > 3 ? Int(args[3]) ?? 1024 : 1024
guard let png = render(palette, size: size) else {
    exit(1)
}
try png.write(to: URL(fileURLWithPath: args[2]))
