import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift generate_icon.swift <output-png-path>\n", stderr)
    exit(1)
}

let outputPath = CommandLine.arguments[1]
let size = 1024
let colorSpace = CGColorSpaceCreateDeviceRGB()

guard let ctx = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: size * 4,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fputs("Failed to create CGContext\n", stderr)
    exit(1)
}

func rgba(_ hex: UInt32, _ alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return CGColor(colorSpace: colorSpace, components: [r, g, b, alpha])!
}

let iconRect = CGRect(x: 24, y: 24, width: 976, height: 976)
let clipPath = CGPath(roundedRect: iconRect, cornerWidth: 220, cornerHeight: 220, transform: nil)
ctx.addPath(clipPath)
ctx.clip()

// Deep night backdrop
let bgColors = [rgba(0x030510), rgba(0x091620)] as CFArray
if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 512, y: 1024), end: CGPoint(x: 512, y: 0), options: [])
}

func drawMushroom(cx: CGFloat, cy: CGFloat, scale: CGFloat = 1.0, poisoned: Bool = false) {
    let capCol = poisoned ? rgba(0x38F8FF) : rgba(0x1CFF42)
    let stemCol = poisoned ? rgba(0xFF42E2) : rgba(0xFF3131)
    let cw = 96 * scale
    let ch = 42 * scale
    ctx.setFillColor(capCol)
    ctx.fillEllipse(in: CGRect(x: cx - cw * 0.5, y: cy, width: cw, height: ch))
    ctx.setFillColor(stemCol)
    ctx.fill(CGRect(x: cx - 22 * scale, y: cy - 38 * scale, width: 44 * scale, height: 42 * scale))
}

drawMushroom(cx: 210, cy: 620, scale: 1.05)
drawMushroom(cx: 790, cy: 520, scale: 1.15)
drawMushroom(cx: 270, cy: 360, scale: 0.95, poisoned: true)
drawMushroom(cx: 740, cy: 290, scale: 0.95)

// Segmented glowing Centipede curving across center
let segs: [(CGFloat, CGFloat, Bool)] = [
    (250, 770, false),
    (340, 780, false),
    (435, 765, false),
    (525, 730, false),
    (600, 660, false),
    (610, 565, false),
    (540, 495, false),
    (445, 485, true) // Head!
]

ctx.setLineCap(.round)
for (idx, seg) in segs.enumerated() {
    let cx = seg.0
    let cy = seg.1
    let isHead = seg.2
    let r: CGFloat = isHead ? 58 : 50

    // Legs
    ctx.setStrokeColor(rgba(0xFFE63B))
    ctx.setLineWidth(12)
    let dy: CGFloat = (idx % 2 == 0) ? 14 : -14
    ctx.move(to: CGPoint(x: cx - r * 0.6, y: cy))
    ctx.addLine(to: CGPoint(x: cx - r - 26, y: cy + dy))
    ctx.move(to: CGPoint(x: cx + r * 0.6, y: cy))
    ctx.addLine(to: CGPoint(x: cx + r + 26, y: cy - dy))
    ctx.strokePath()

    // Segment disc
    ctx.setFillColor(isHead ? rgba(0xFF2828) : rgba(0x26FF52))
    ctx.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))

    // Dorsal sheen
    ctx.setFillColor(rgba(0xFFFFFF, 0.28))
    ctx.fillEllipse(in: CGRect(x: cx - r * 0.45, y: cy + r * 0.05, width: r * 0.9, height: r * 0.55))

    if isHead {
        // Bright Atari eyes
        ctx.setFillColor(rgba(0xFFFFFF))
        ctx.fill(CGRect(x: cx - 34, y: cy + 10, width: 22, height: 22))
        ctx.fill(CGRect(x: cx - 34, y: cy - 32, width: 22, height: 22))
        ctx.setFillColor(rgba(0x111122))
        ctx.fill(CGRect(x: cx - 30, y: cy + 16, width: 10, height: 10))
        ctx.fill(CGRect(x: cx - 30, y: cy - 26, width: 10, height: 10))
    }
}

// Laser Dart shooting upward toward Centipede Head
ctx.setFillColor(rgba(0xFF2E38))
ctx.fill(CGRect(x: 498, y: 295, width: 28, height: 115))
ctx.setFillColor(rgba(0xFFFFFF))
ctx.fill(CGRect(x: 506, y: 315, width: 12, height: 95))

// Bug Blaster at bottom
let bx: CGFloat = 512
let by: CGFloat = 175
ctx.beginPath()
ctx.move(to: CGPoint(x: bx, y: by + 76))
ctx.addLine(to: CGPoint(x: bx - 74, y: by - 58))
ctx.addLine(to: CGPoint(x: bx, y: by - 32))
ctx.addLine(to: CGPoint(x: bx + 74, y: by - 58))
ctx.closePath()
ctx.setFillColor(rgba(0xFFFFFF))
ctx.fillPath()
ctx.setFillColor(rgba(0xFF2E38))
ctx.fill(CGRect(x: bx - 14, y: by - 14, width: 28, height: 48))

// Outer rim glow
ctx.resetClip()
ctx.addPath(clipPath)
ctx.setStrokeColor(rgba(0x26FF52, 0.48))
ctx.setLineWidth(8)
ctx.strokePath()

guard let cgImage = ctx.makeImage() else {
    fputs("Failed to make CGImage\n", stderr)
    exit(1)
}
let rep = NSBitmapImageRep(cgImage: cgImage)
guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}

let outURL = URL(fileURLWithPath: outputPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try pngData.write(to: outURL)
print("Generated icon at \(outputPath)")
