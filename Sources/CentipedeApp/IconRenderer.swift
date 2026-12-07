import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Draws the 1024px macOS app icon directly from the game's Hi-Res art (`CentipedeApp --icon <file.png>`).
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

        // Soft icon drop shadow
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: Art.rgb(0, 0, 0, 0.55))
        ctx.addPath(shape)
        ctx.setFillColor(Art.rgb(0.03, 0.05, 0.07))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(shape)
        ctx.clip()

        // 1. Crisp Hi-Res obsidian-slate tile floor (zero mist/haze)
        Art.linear(ctx, shape, [Art.rgb(0.03, 0.05, 0.07), Art.rgb(0.04, 0.07, 0.09), Art.rgb(0.02, 0.035, 0.05)],
                   CGPoint(x: inset, y: S - inset), CGPoint(x: S - inset, y: inset), locations: [0, 0.5, 1])

        let cell: CGFloat = 76
        var rng = SplitMix(seed: 29)
        var rowIdx = 0
        var y = inset + 28
        while y < S - inset {
            var colIdx = 0
            var x = inset + 28
            while x < S - inset {
                let jitter = CGFloat(rng.unit() - 0.5) * 0.012
                let checker: CGFloat = ((rowIdx + colIdx) % 2 == 0) ? 0.008 : 0.0
                let shade = 0.045 + jitter + checker
                let cellRect = CGRect(x: x + 2, y: y + 2, width: cell - 4, height: cell - 4)
                let cellPath = CGPath(roundedRect: cellRect, cornerWidth: 6, cornerHeight: 6, transform: nil)
                Art.fill(ctx, cellPath, Art.rgb(shade * 0.72, shade * 1.10, shade * 1.28))
                Art.stroke(ctx, cellPath, Art.rgb(0.25, 0.90, 0.78, 0.09), 1.4)
                x += cell
                colIdx += 1
            }
            y += cell
            rowIdx += 1
        }

        // Crisp dashed patrol-zone line near bottom play zone
        let patrolY: CGFloat = 315
        var dx = inset + 22
        while dx < S - inset - 22 {
            Art.line(ctx, (dx, patrolY), (dx + 22, patrolY), Art.rgb(0.32, 0.92, 0.82, 0.38), 3.0)
            dx += 42
        }

        // Crisp glowing teal arena inner rail (matches MODERN HD arena frame)
        let innerBorder = CGPath(roundedRect: tile.insetBy(dx: 16, dy: 16), cornerWidth: 168, cornerHeight: 168, transform: nil)
        Art.stroke(ctx, innerBorder, Art.rgb(0.28, 0.95, 0.82, 0.25), 9)
        Art.stroke(ctx, innerBorder, Art.rgb(0.45, 0.96, 0.86, 0.90), 3.2)

        // Exact premultiplied RGB-multiply sprite compositor (matches Metal tex.sample * in.color)
        func drawSprite(pxSize: (Int, Int) = (200, 200), design: CGSize = CGSize(width: 40, height: 40),
                        at p: CGPoint, scale sc: CGFloat, rotate: CGFloat = 0,
                        tint: (CGFloat, CGFloat, CGFloat) = (1, 1, 1),
                        _ draw: (CGContext) -> Void) {
            let w = pxSize.0, h = pxSize.1
            var bytes = [UInt8](repeating: 0, count: w * h * 4)
            let img: CGImage? = bytes.withUnsafeMutableBytes { raw in
                guard let base = raw.baseAddress,
                      let sctx = CGContext(data: base, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                           space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
                sctx.setAllowsAntialiasing(true)
                sctx.setShouldAntialias(true)
                sctx.saveGState()
                sctx.scaleBy(x: CGFloat(w) / design.width, y: CGFloat(h) / design.height)
                draw(sctx)
                sctx.restoreGState()

                if tint != (1, 1, 1) {
                    let tr = Float(tint.0), tg = Float(tint.1), tb = Float(tint.2)
                    let ptr = base.assumingMemoryBound(to: UInt8.self)
                    for i in stride(from: 0, to: w * h * 4, by: 4) {
                        if ptr[i + 3] == 0 { continue }
                        ptr[i + 0] = UInt8(min(255, max(0, (Float(ptr[i + 0]) * tr).rounded())))
                        ptr[i + 1] = UInt8(min(255, max(0, (Float(ptr[i + 1]) * tg).rounded())))
                        ptr[i + 2] = UInt8(min(255, max(0, (Float(ptr[i + 2]) * tb).rounded())))
                    }
                }
                return sctx.makeImage()
            }
            guard let cgImg = img else { return }
            let drawW = design.width * sc, drawH = design.height * sc
            ctx.saveGState()
            ctx.interpolationQuality = .high
            ctx.translateBy(x: p.x, y: p.y)
            ctx.rotate(by: rotate)
            ctx.draw(cgImg, in: CGRect(x: -drawW * 0.5, y: -drawH * 0.5, width: drawW, height: drawH))
            ctx.restoreGState()
        }

        // Wave-1 Hi-Res palette multipliers
        let tealCap: (CGFloat, CGFloat, CGFloat) = (0.25, 0.91, 0.78)
        let creamStem: (CGFloat, CGFloat, CGFloat) = (0.85, 0.90, 0.82)
        let blightCap: (CGFloat, CGFloat, CGFloat) = (0.60, 0.30, 1.00)
        let blightStem: (CGFloat, CGFloat, CGFloat) = (0.23, 0.11, 0.33)
        let wyrmBodyTint: (CGFloat, CGFloat, CGFloat) = (0.56, 0.75, 0.29)
        let wyrmHeadTint: (CGFloat, CGFloat, CGFloat) = (0.92, 0.64, 0.23)
        let wyrmLegTint: (CGFloat, CGFloat, CGFloat) = (0.23, 0.16, 0.09)
        let lumenTint: (CGFloat, CGFloat, CGFloat) = (0.96, 0.90, 0.72)

        func drawMushroom(at p: CGPoint, scale sc: CGFloat, hp: Int, poisoned: Bool = false) {
            let capT = poisoned ? blightCap : tealCap
            let stemT = poisoned ? blightStem : creamStem
            drawSprite(at: p, scale: sc, tint: stemT) { Art.drawMushStem($0, hp: hp) }
            drawSprite(at: p, scale: sc, tint: capT) { Art.drawPod($0, hp: hp, blighted: poisoned) }
            Art.radial(ctx, [Art.rgb(capT.0, capT.1, capT.2, 0.26), Art.rgb(capT.0, capT.1, capT.2, 0)],
                       center: CGPoint(x: p.x, y: p.y + sc * 5), radius: sc * 22)
        }

        // 2. Sculpted 3D Toadstool Mushrooms scattered naturally on the tile grid
        drawMushroom(at: CGPoint(x: 265, y: 675), scale: 3.6, hp: 4)
        drawMushroom(at: CGPoint(x: 745, y: 430), scale: 3.8, hp: 4)
        drawMushroom(at: CGPoint(x: 285, y: 360), scale: 3.2, hp: 4)
        drawMushroom(at: CGPoint(x: 565, y: 515), scale: 3.5, hp: 3)
        drawMushroom(at: CGPoint(x: 250, y: 520), scale: 3.8, hp: 4, poisoned: true)
        drawMushroom(at: CGPoint(x: 710, y: 715), scale: 5.4, hp: 4) // hero mushroom near centipede head

        // 3. S-Curving Armoured Hi-Res Centipede winding cleanly past the hero mushroom
        let chain: [(CGFloat, CGFloat, CGFloat, Int)] = [
            (235, 765, -0.08, 0),
            (315, 755, -0.22, 1),
            (395, 730, -0.44, 0),
            (465, 685, -0.62, 1),
            (530, 645, -0.52, 0),
        ]
        for (x, y, ang, frame) in chain {
            drawSprite(at: CGPoint(x: x, y: y), scale: 3.6, rotate: ang, tint: wyrmLegTint) { Art.drawWyrmLegs($0, frame: frame) }
        }
        for (x, y, ang, _) in chain {
            drawSprite(at: CGPoint(x: x, y: y), scale: 3.6, rotate: ang, tint: wyrmBodyTint, Art.drawWyrmBody)
            drawSprite(at: CGPoint(x: x, y: y), scale: 3.6, rotate: ang, tint: (1.0, 0.85, 0.42), Art.drawWyrmSpiracles)
        }
        drawSprite(at: CGPoint(x: 602, y: 620), scale: 3.9, rotate: -0.35, tint: wyrmLegTint) { Art.drawWyrmLegs($0, frame: 1) }
        drawSprite(at: CGPoint(x: 602, y: 620), scale: 3.9, rotate: -0.35, tint: wyrmHeadTint, Art.drawWyrmHead)
        drawSprite(at: CGPoint(x: 602, y: 620), scale: 3.9, rotate: -0.35, tint: (0.55, 0.96, 0.88), Art.drawWyrmEyes)

        // 4. Lumen firing a crisp golden bolt straight up into the advancing Centipede
        let boltPt = CGPoint(x: 470, y: 445)
        Art.radial(ctx, [Art.rgb(1.0, 0.86, 0.35, 0.42), Art.rgb(1.0, 0.72, 0.20, 0)], center: boltPt, radius: 75)
        drawSprite(pxSize: (64, 160), design: CGSize(width: 8, height: 20), at: boltPt, scale: 6.2,
                   tint: (1.0, 0.88, 0.45), Art.drawThorn)

        let lumenPt = CGPoint(x: 470, y: 235)
        Art.radial(ctx, [Art.rgb(1.0, 0.84, 0.40, 0.72), Art.rgb(1.0, 0.75, 0.25, 0)],
                   center: CGPoint(x: lumenPt.x, y: lumenPt.y - 12), radius: 108)
        drawSprite(at: lumenPt, scale: 4.6, tint: lumenTint, Art.drawLumen)
        drawSprite(at: lumenPt, scale: 4.6, tint: (1.0, 0.90, 0.50), Art.drawLumenGlow)

        ctx.restoreGState()
        Art.stroke(ctx, shape, Art.rgb(1, 1, 1, 0.14), 4)

        guard let img = ctx.makeImage() else { return }
        let url = URL(fileURLWithPath: path)
        if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, nil)
            CGImageDestinationFinalize(dest)
        }
    }
}
