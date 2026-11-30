import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Draws the 1024px app icon from the game's own art (`BlightwyrmApp --icon <file.png>`).
enum IconRenderer {
    static func write(to path: String) {
        let size = 1024
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        let S = CGFloat(size)
        let inset: CGFloat = 100
        let tile = CGRect(x: inset, y: inset, width: S - inset * 2, height: S - inset * 2)
        let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: Art.rgb(0, 0, 0, 0.5))
        ctx.addPath(shape)
        ctx.setFillColor(Art.rgb(0.05, 0.02, 0.05))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(shape)
        ctx.clip()
        // Night soil, moss and drifting spores
        Art.linear(ctx, shape, [Art.rgb(0.05, 0.07, 0.05), Art.rgb(0.1, 0.16, 0.1), Art.rgb(0.04, 0.05, 0.04)],
                   CGPoint(x: 0, y: S - inset), CGPoint(x: 0, y: inset), locations: [0, 0.5, 1])
        var r = SplitMix(seed: 12)
        for _ in 0..<60 {
            let x = inset + CGFloat(r.unit()) * tile.width, y = inset + CGFloat(r.unit()) * tile.height
            Art.radial(ctx, [Art.rgb(0.4, 1, 0.7, 0.8), Art.rgb(0.4, 1, 0.7, 0)], center: CGPoint(x: x, y: y), radius: 3 + CGFloat(r.unit()) * 5)
        }
        // A spore pod and the wyrm coiling past it, tinted teal and amber
        func tinted(_ draw: (CGContext) -> Void, at p: CGPoint, scale sc: CGFloat, rotate: CGFloat, tint: CGColor) {
            ctx.saveGState()
            ctx.translateBy(x: p.x, y: p.y)
            ctx.rotate(by: rotate)
            ctx.scaleBy(x: sc, y: sc)
            ctx.translateBy(x: -20, y: -20)
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            draw(ctx)
            // Colour only where the art is: sourceAtop keeps the sprite's alpha and most of its shading.
            ctx.setBlendMode(.sourceAtop)
            ctx.setFillColor(tint.copy(alpha: 0.5) ?? tint)
            ctx.fill(CGRect(x: -10, y: -10, width: 60, height: 60))
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        }
        Art.radial(ctx, [Art.rgb(0.3, 1, 0.8, 0.6), Art.rgb(0.3, 1, 0.8, 0)], center: CGPoint(x: 700, y: 690), radius: 170)
        tinted({ Art.drawPod($0, hp: 4, blighted: false) }, at: CGPoint(x: 700, y: 690), scale: 7, rotate: 0, tint: Art.rgb(0.35, 0.95, 0.8))
        let chain: [(CGFloat, CGFloat, CGFloat)] = [(260, 330, 0.3), (350, 380, 0.5), (440, 440, 0.55), (520, 510, 0.7)]
        for (x, y, a) in chain {
            tinted({ Art.drawWyrmLegs($0, frame: 0) }, at: CGPoint(x: x, y: y), scale: 3.6, rotate: a, tint: Art.rgb(0.45, 0.35, 0.25))
            tinted(Art.drawWyrmBody, at: CGPoint(x: x, y: y), scale: 3.6, rotate: a, tint: Art.rgb(0.6, 0.78, 0.3))
        }
        tinted(Art.drawWyrmHead, at: CGPoint(x: 600, y: 590), scale: 4.2, rotate: 0.8, tint: Art.rgb(0.95, 0.65, 0.25))
        // Lumen's lantern glow below
        Art.radial(ctx, [Art.rgb(1, 0.85, 0.45, 0.9), Art.rgb(1, 0.85, 0.45, 0)], center: CGPoint(x: 420, y: 200), radius: 120)
        ctx.saveGState()
        ctx.translateBy(x: 420 - 100, y: 200 - 100)
        ctx.scaleBy(x: 5, y: 5)
        Art.drawLumen(ctx)
        ctx.restoreGState()
        ctx.restoreGState()
        Art.stroke(ctx, shape, Art.rgb(1, 1, 1, 0.12), 4)

        guard let img = ctx.makeImage() else { return }
        let url = URL(fileURLWithPath: path)
        if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, nil)
            CGImageDestinationFinalize(dest)
        }
    }
}
