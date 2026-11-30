import AppKit
import CoreGraphics
import CoreText

/// Original sprite art for CENTIPEDE, drawn procedurally so it stays crisp at any resolution.
/// Every design is drawn in its own design space (y up) and scaled into the atlas cell.
enum Art {
    typealias Add = (_ name: String, _ w: Int, _ h: Int, _ design: CGSize?, _ draw: @escaping (CGContext) -> Void) -> Void

    // MARK: helpers

    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    static func path(_ pts: [(CGFloat, CGFloat)], close: Bool = true) -> CGPath {
        let p = CGMutablePath()
        guard let f = pts.first else { return p }
        p.move(to: CGPoint(x: f.0, y: f.1))
        for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
        if close { p.closeSubpath() }
        return p
    }

    static func mirrored(_ pts: [(CGFloat, CGFloat)], about cx: CGFloat) -> [(CGFloat, CGFloat)] {
        pts.map { (2 * cx - $0.0, $0.1) }
    }

    static func linear(_ ctx: CGContext, _ p: CGPath, _ colors: [CGColor], _ a: CGPoint, _ b: CGPoint, locations: [CGFloat]? = nil) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.clip()
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locations)!
        ctx.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    static func radial(_ ctx: CGContext, _ colors: [CGColor], center: CGPoint, radius: CGFloat, locations: [CGFloat]? = nil,
                       clip: CGPath? = nil) {
        ctx.saveGState()
        if let clip { ctx.addPath(clip); ctx.clip() }
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locations)!
        ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
        ctx.restoreGState()
    }

    static func stroke(_ ctx: CGContext, _ p: CGPath, _ c: CGColor, _ w: CGFloat, cap: CGLineCap = .round) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.setStrokeColor(c)
        ctx.setLineWidth(w)
        ctx.setLineCap(cap)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    static func fill(_ ctx: CGContext, _ p: CGPath, _ c: CGColor) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.setFillColor(c)
        ctx.fillPath()
        ctx.restoreGState()
    }

    static func line(_ ctx: CGContext, _ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat), _ c: CGColor, _ w: CGFloat) {
        stroke(ctx, path([a, b], close: false), c, w)
    }

    static func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2), transform: nil)
    }

    static func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 0) -> CGPath {
        r > 0 ? CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
              : CGPath(rect: CGRect(x: x, y: y, width: w, height: h), transform: nil)
    }

    /// Diagonal hazard stripes clipped to a path.
    static func hazard(_ ctx: CGContext, _ clip: CGPath, from x0: CGFloat, to x1: CGFloat, y0: CGFloat, y1: CGFloat,
                       width: CGFloat, a: CGColor, b: CGColor) {
        ctx.saveGState()
        ctx.addPath(clip)
        ctx.clip()
        ctx.setFillColor(a)
        ctx.fill(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0))
        ctx.setFillColor(b)
        var x = x0 - (y1 - y0)
        while x < x1 {
            ctx.addPath(path([(x, y0), (x + width, y0), (x + width + (y1 - y0), y1), (x + (y1 - y0), y1)]))
            ctx.fillPath()
            x += width * 2
        }
        ctx.restoreGState()
    }

    static func rivets(_ ctx: CGContext, _ pts: [(CGFloat, CGFloat)], r: CGFloat) {
        for p in pts {
            radial(ctx, [rgb(0.85, 0.87, 0.9), rgb(0.3, 0.32, 0.36)], center: CGPoint(x: p.0 - r * 0.3, y: p.1 + r * 0.3), radius: r * 1.2,
                   clip: circle(p.0, p.1, r))
        }
    }

    static func text(_ ctx: CGContext, _ s: String, at p: CGPoint, size: CGFloat, color: CGColor, font: String = "AvenirNextCondensed-Heavy",
                     kern: CGFloat = 0) {
        let f = CTFontCreateWithName(font as CFString, size, nil)
        let attr = NSAttributedString(string: s, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): f,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
            NSAttributedString.Key(kCTKernAttributeName as String): kern
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let w = CTLineGetTypographicBounds(line, nil, nil, nil)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: p.x - CGFloat(w) / 2, y: p.y)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    // Palette
    static let steelLight = rgb(0.80, 0.83, 0.88)
    static let steelMid = rgb(0.46, 0.49, 0.56)
    static let steelDark = rgb(0.17, 0.18, 0.22)
    static let ink = rgb(0.05, 0.05, 0.07)
    static let amber = rgb(1.0, 0.68, 0.12)
    static let hazardDark = rgb(0.1, 0.1, 0.1)

    // MARK: registry

    static func register(_ add: Add) {
        add("white", 8, 8, nil) { ctx in
            ctx.setFillColor(rgb(1, 1, 1)); ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        for hp in 1...4 {
            add("pod\(hp)", 160, 160, CGSize(width: 40, height: 40)) { ctx in drawPod(ctx, hp: hp, blighted: false) }
            add("blight\(hp)", 160, 160, CGSize(width: 40, height: 40)) { ctx in drawPod(ctx, hp: hp, blighted: true) }
            add("podGlow\(hp)", 160, 160, CGSize(width: 40, height: 40)) { ctx in drawPodGlow(ctx, hp: hp) }
        }
        add("wyrmHead", 200, 200, CGSize(width: 40, height: 40), drawWyrmHead)
        add("wyrmEyes", 200, 200, CGSize(width: 40, height: 40), drawWyrmEyes)
        add("wyrmBody", 200, 200, CGSize(width: 40, height: 40), drawWyrmBody)
        add("wyrmSpiracles", 200, 200, CGSize(width: 40, height: 40), drawWyrmSpiracles)
        add("wyrmLegs0", 200, 200, CGSize(width: 40, height: 40)) { ctx in drawWyrmLegs(ctx, frame: 0) }
        add("wyrmLegs1", 200, 200, CGSize(width: 40, height: 40)) { ctx in drawWyrmLegs(ctx, frame: 1) }
        add("lumen", 200, 200, CGSize(width: 40, height: 40), drawLumen)
        add("lumenGlow", 200, 200, CGSize(width: 40, height: 40), drawLumenGlow)
        add("stiltmite0", 280, 280, CGSize(width: 70, height: 70)) { ctx in drawStiltmite(ctx, frame: 0) }
        add("stiltmite1", 280, 280, CGSize(width: 70, height: 70)) { ctx in drawStiltmite(ctx, frame: 1) }
        add("stiltmiteGlow", 280, 280, CGSize(width: 70, height: 70), drawStiltmiteGlow)
        add("sporedrop0", 160, 160, CGSize(width: 40, height: 40)) { ctx in drawSporedrop(ctx, frame: 0) }
        add("sporedrop1", 160, 160, CGSize(width: 40, height: 40)) { ctx in drawSporedrop(ctx, frame: 1) }
        add("blightmoth0", 240, 240, CGSize(width: 60, height: 60)) { ctx in drawBlightmoth(ctx, frame: 0) }
        add("blightmoth1", 240, 240, CGSize(width: 60, height: 60)) { ctx in drawBlightmoth(ctx, frame: 1) }
        add("blightmothGlow", 240, 240, CGSize(width: 60, height: 60), drawBlightmothGlow)
        add("thorn", 64, 160, CGSize(width: 8, height: 20), drawThorn)
        add("dot", 128, 128, CGSize(width: 1, height: 1), drawDot)
        add("spark", 128, 32, CGSize(width: 4, height: 1), drawSpark)
        add("smoke", 128, 128, CGSize(width: 1, height: 1), drawSmoke)
        add("ring", 256, 256, CGSize(width: 1, height: 1), drawRing)
        add("flare", 256, 256, CGSize(width: 1, height: 1), drawFlare)
        add("beam", 64, 64, CGSize(width: 1, height: 1), drawBeam)
        add("bolt", 128, 48, CGSize(width: 8, height: 3), drawBolt)
        add("reticle", 160, 160, CGSize(width: 100, height: 100), drawReticle)
        for i in 0..<4 {
            add("debris\(i)", 96, 96, CGSize(width: 20, height: 20)) { ctx in drawChitin(ctx, seed: i) }
        }
        add("logo", 2400, 520, CGSize(width: 1200, height: 260), drawLogo)
        add("vignetteBar", 256, 64, CGSize(width: 1, height: 1), drawBar)
    }

    // MARK: Effects

    static func drawDot(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.5), rgb(1, 1, 1, 0.12), rgb(1, 1, 1, 0)], center: CGPoint(x: 0.5, y: 0.5),
               radius: 0.5, locations: [0, 0.2, 0.55, 1])
    }

    static func drawSpark(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.scaleBy(x: 1, y: 0.25)
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.4), rgb(1, 1, 1, 0)], center: CGPoint(x: 2, y: 2), radius: 2, locations: [0, 0.3, 1])
        ctx.restoreGState()
    }

    static func drawSmoke(_ ctx: CGContext) {
        var r = SplitMix(seed: 7)
        for _ in 0..<26 {
            let x = 0.5 + (r.unit() - 0.5) * 0.4, y = 0.5 + (r.unit() - 0.5) * 0.4
            let rad = 0.12 + r.unit() * 0.22
            radial(ctx, [rgb(1, 1, 1, 0.22), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: y), radius: rad)
        }
    }

    static func drawRing(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 0), rgb(1, 1, 1, 0), rgb(1, 1, 1, 0.3), rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)],
               center: CGPoint(x: 0.5, y: 0.5), radius: 0.5, locations: [0, 0.6, 0.82, 0.9, 1])
    }

    static func drawFlare(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 0.5, y: 0.5), radius: 0.18)
        for a in [0.0, CGFloat.pi / 2] {
            ctx.saveGState()
            ctx.translateBy(x: 0.5, y: 0.5)
            ctx.rotate(by: a)
            ctx.scaleBy(x: 1, y: 0.04)
            radial(ctx, [rgb(1, 1, 1, 0.9), rgb(1, 1, 1, 0)], center: .zero, radius: 0.5)
            ctx.restoreGState()
        }
    }

    static func drawBeam(_ ctx: CGContext) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(1, 1, 1, 0), rgb(1, 1, 1, 0.35), rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.35), rgb(1, 1, 1, 0)] as CFArray,
                           locations: [0, 0.3, 0.5, 0.7, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: 1), options: [])
    }

    static func drawBolt(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.scaleBy(x: 1, y: 3.0 / 8.0)
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.6), rgb(1, 1, 1, 0)], center: CGPoint(x: 4, y: 4), radius: 4, locations: [0, 0.35, 1])
        ctx.restoreGState()
    }

    static func drawReticle(_ ctx: CGContext) {
        stroke(ctx, circle(50, 50, 30), rgb(1, 1, 1, 0.9), 3)
        for k in 0..<4 {
            let a = CGFloat(k) * .pi / 2
            line(ctx, (50 + cos(a) * 36, 50 + sin(a) * 36), (50 + cos(a) * 46, 50 + sin(a) * 46), rgb(1, 1, 1, 0.9), 4)
        }
        fill(ctx, circle(50, 50, 3), rgb(1, 1, 1))
    }

    static func drawDebris(_ ctx: CGContext, seed: Int) {
        var r = SplitMix(seed: UInt64(seed + 11))
        var pts: [(CGFloat, CGFloat)] = []
        let n = 5 + seed % 3
        for k in 0..<n {
            let a = CGFloat(k) / CGFloat(n) * 2 * .pi + CGFloat(r.unit()) * 0.5
            let rad = 4 + CGFloat(r.unit()) * 5.5
            pts.append((10 + cos(a) * rad, 10 + sin(a) * rad))
        }
        let p = path(pts)
        linear(ctx, p, [steelLight, steelMid, steelDark], CGPoint(x: 3, y: 17), CGPoint(x: 17, y: 3))
        stroke(ctx, p, ink, 0.8)
        if seed % 2 == 0 {
            hazard(ctx, p, from: 2, to: 18, y0: 9, y1: 12, width: 1.5, a: amber, b: hazardDark)
        }
    }

    static func drawBar(_ ctx: CGContext) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(1, 1, 1, 0), rgb(1, 1, 1, 1), rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)] as CFArray,
                           locations: [0, 0.18, 0.82, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 1, y: 0), options: [])
    }

    // Creatures are drawn top-down in pale neutral tones so each wave's palette can tint them.
    static let pale = rgb(0.96, 0.96, 0.94)
    static let mid = rgb(0.62, 0.62, 0.6)
    static let shade = rgb(0.3, 0.3, 0.3)

    // MARK: Spore pods — clustered fungal caps that crumble lobe by lobe

    static func capPath(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, seed: Int) -> CGPath {
        var rr = SplitMix(seed: UInt64(seed + 5))
        let p = CGMutablePath()
        let n = 11
        for k in 0...n {
            let a = CGFloat(k) / CGFloat(n) * 2 * .pi
            let wob = 0.86 + CGFloat(rr.unit()) * 0.2
            let q = CGPoint(x: cx + cos(a) * r * wob, y: cy + sin(a) * r * wob * 0.92)
            if k == 0 { p.move(to: q) } else { p.addLine(to: q) }
        }
        p.closeSubpath()
        return p
    }

    static func drawCap(_ ctx: CGContext, _ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, seed: Int, blighted: Bool, cracked: Bool) {
        let cap = capPath(cx, cy, r, seed: seed)
        // Shadow under the cap
        fill(ctx, capPath(cx + 1.2, cy - 1.6, r, seed: seed), rgb(0, 0, 0, 0.45))
        if blighted {
            linear(ctx, cap, [rgb(0.55, 0.5, 0.58), rgb(0.22, 0.18, 0.26), rgb(0.08, 0.06, 0.1)],
                   CGPoint(x: cx - r, y: cy + r), CGPoint(x: cx + r, y: cy - r), locations: [0, 0.5, 1])
        } else {
            radial(ctx, [pale, mid, shade], center: CGPoint(x: cx - r * 0.35, y: cy + r * 0.35), radius: r * 1.5,
                   locations: [0, 0.55, 1], clip: cap)
        }
        // Gill ring and freckles
        stroke(ctx, capPath(cx, cy, r * 0.62, seed: seed + 3), rgb(0, 0, 0, 0.18), 0.6)
        var rr = SplitMix(seed: UInt64(seed + 17))
        for _ in 0..<4 {
            let a = CGFloat(rr.unit()) * 2 * .pi, d = CGFloat(rr.unit()) * r * 0.55
            fill(ctx, circle(cx + cos(a) * d, cy + sin(a) * d, r * 0.1), rgb(1, 1, 1, blighted ? 0.25 : 0.55))
        }
        if blighted {
            for k in 0..<3 {
                let a = CGFloat(k) * 2.1 + CGFloat(seed)
                line(ctx, (cx, cy), (cx + cos(a) * r * 0.9, cy + sin(a) * r * 0.8), rgb(0.8, 1, 0.4, 0.55), 0.8)
            }
        }
        if cracked {
            line(ctx, (cx - r * 0.5, cy + r * 0.2), (cx - r * 0.05, cy - r * 0.1), ink, 0.9)
            line(ctx, (cx - r * 0.05, cy - r * 0.1), (cx + r * 0.2, cy - r * 0.55), ink, 0.8)
        }
        stroke(ctx, cap, ink, 1.1)
    }

    /// Three lobes at full health; each hit takes one away until a cracked stub is left.
    static func drawPod(_ ctx: CGContext, hp: Int, blighted: Bool) {
        // Stalk stubs
        fill(ctx, rect(17, 8, 6, 8, r: 2), rgb(0.5, 0.48, 0.44))
        let lobes: [(CGFloat, CGFloat, CGFloat, Int)] = [(14, 21, 9.5, 1), (26, 23, 8.5, 2), (20, 14, 8, 3), (21, 22, 11, 4)]
        switch hp {
        case 4:
            drawCap(ctx, lobes[0].0, lobes[0].1, lobes[0].2, seed: 1, blighted: blighted, cracked: false)
            drawCap(ctx, lobes[1].0, lobes[1].1, lobes[1].2, seed: 2, blighted: blighted, cracked: false)
            drawCap(ctx, lobes[2].0, lobes[2].1, lobes[2].2, seed: 3, blighted: blighted, cracked: false)
            drawCap(ctx, 20, 26, 7, seed: 6, blighted: blighted, cracked: false)
        case 3:
            drawCap(ctx, lobes[0].0, lobes[0].1, lobes[0].2, seed: 1, blighted: blighted, cracked: false)
            drawCap(ctx, lobes[2].0, lobes[2].1, lobes[2].2, seed: 3, blighted: blighted, cracked: true)
            drawCap(ctx, 20, 26, 7, seed: 6, blighted: blighted, cracked: false)
        case 2:
            drawCap(ctx, lobes[0].0, lobes[0].1, lobes[0].2 * 0.9, seed: 1, blighted: blighted, cracked: true)
            drawCap(ctx, 23, 16, 6, seed: 7, blighted: blighted, cracked: false)
        default:
            drawCap(ctx, 19, 18, 7.5, seed: 8, blighted: blighted, cracked: true)
            for (x, y) in [(10.0, 10.0), (29.0, 12.0), (27.0, 28.0)] as [(CGFloat, CGFloat)] {
                fill(ctx, circle(x, y, 1.6), rgb(0.5, 0.45, 0.4, 0.8))
            }
        }
    }

    static func drawPodGlow(_ ctx: CGContext, hp: Int) {
        let spots: [[(CGFloat, CGFloat)]] = [[(19, 18)], [(14, 21), (23, 16)], [(14, 21), (20, 14), (20, 26)],
                                             [(14, 21), (26, 23), (20, 14), (20, 26)]]
        for (x, y) in spots[hp - 1] {
            radial(ctx, [rgb(1, 1, 1, 0.9), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: y), radius: 6)
        }
    }

    // MARK: The Centipede — armoured larva, drawn facing right (+x)

    static func drawWyrmHead(_ ctx: CGContext) {
        // Mandibles
        for s: CGFloat in [-1, 1] {
            let m = CGMutablePath()
            m.move(to: CGPoint(x: 26, y: 20 + s * 5))
            m.addQuadCurve(to: CGPoint(x: 37, y: 20 + s * 1.5), control: CGPoint(x: 36, y: 20 + s * 9))
            m.addQuadCurve(to: CGPoint(x: 28, y: 20 + s * 3), control: CGPoint(x: 32, y: 20 + s * 4))
            m.closeSubpath()
            linear(ctx, m, [rgb(0.35, 0.3, 0.25), rgb(0.1, 0.08, 0.06)], CGPoint(x: 26, y: 20), CGPoint(x: 37, y: 20))
            stroke(ctx, m, ink, 0.8)
        }
        // Antennae swept back
        for s: CGFloat in [-1, 1] {
            let a = CGMutablePath()
            a.move(to: CGPoint(x: 24, y: 20 + s * 6))
            a.addQuadCurve(to: CGPoint(x: 16, y: 20 + s * 17), control: CGPoint(x: 26, y: 20 + s * 15))
            stroke(ctx, a, rgb(0.25, 0.25, 0.25), 1.1)
            fill(ctx, circle(16, 20 + s * 17, 1.3), rgb(0.25, 0.25, 0.25))
        }
        // Head capsule: a broad shield of plates
        let shield = path([(8, 20), (12, 31), (22, 33), (29, 27), (31, 20), (29, 13), (22, 7), (12, 9)])
        radial(ctx, [pale, mid, shade], center: CGPoint(x: 15, y: 25), radius: 22, locations: [0, 0.5, 1], clip: shield)
        stroke(ctx, shield, ink, 1.4)
        // Plate seams and a crest
        line(ctx, (12, 20), (29, 20), rgb(0, 0, 0, 0.3), 0.8)
        line(ctx, (14, 28), (22, 31), rgb(0, 0, 0, 0.25), 0.7)
        line(ctx, (14, 12), (22, 9), rgb(0, 0, 0, 0.25), 0.7)
        let crest = path([(9, 20), (16, 23), (24, 20), (16, 17)])
        fill(ctx, crest, rgb(1, 1, 1, 0.35))
        // Eye sockets (the glow sprite lights them)
        for (x, y) in [(25.0, 25.0), (25.0, 15.0), (21.0, 27.5), (21.0, 12.5)] as [(CGFloat, CGFloat)] {
            fill(ctx, circle(x, y, 1.9), rgb(0.05, 0.02, 0.02))
        }
    }

    static func drawWyrmEyes(_ ctx: CGContext) {
        for (x, y) in [(25.0, 25.0), (25.0, 15.0), (21.0, 27.5), (21.0, 12.5)] as [(CGFloat, CGFloat)] {
            radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: y), radius: 3.6)
        }
    }

    static func drawWyrmBody(_ ctx: CGContext) {
        // A barrel-shaped segment: overlapping chitin rings over a soft body
        let body = path([(6, 20), (9, 30), (18, 33), (28, 31), (33, 20), (28, 9), (18, 7), (9, 10)])
        radial(ctx, [pale, mid, shade], center: CGPoint(x: 15, y: 25), radius: 22, locations: [0, 0.5, 1], clip: body)
        stroke(ctx, body, ink, 1.3)
        // Ring ridges across the back
        for x: CGFloat in [14, 22] {
            let r = CGMutablePath()
            r.move(to: CGPoint(x: x, y: 8))
            r.addQuadCurve(to: CGPoint(x: x, y: 32), control: CGPoint(x: x + 4, y: 20))
            stroke(ctx, r, rgb(0, 0, 0, 0.3), 1)
            let hl = CGMutablePath()
            hl.move(to: CGPoint(x: x + 1.5, y: 10))
            hl.addQuadCurve(to: CGPoint(x: x + 1.5, y: 30), control: CGPoint(x: x + 5.5, y: 20))
            stroke(ctx, hl, rgb(1, 1, 1, 0.25), 0.8)
        }
        // Dorsal spines
        for x: CGFloat in [11, 19, 27] {
            fill(ctx, path([(x - 2, 20), (x + 2.5, 21.5), (x - 2, 23)]), rgb(0.2, 0.2, 0.2, 0.8))
        }
    }

    static func drawWyrmSpiracles(_ ctx: CGContext) {
        for x: CGFloat in [11, 19, 27] {
            for s: CGFloat in [-1, 1] { radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: 20 + s * 8), radius: 2.4) }
        }
    }

    static func drawWyrmLegs(_ ctx: CGContext, frame: Int) {
        for (i, x) in ([12, 20, 28] as [CGFloat]).enumerated() {
            let swing: CGFloat = ((i + frame) % 2 == 0) ? 3 : -3
            for s: CGFloat in [-1, 1] {
                let hip = (x, 20 + s * 9)
                let knee = (x + swing * 0.6, 20 + s * 14)
                let foot = (x + swing, 20 + s * 18)
                line(ctx, hip, knee, rgb(0.35, 0.35, 0.35), 1.6)
                line(ctx, knee, foot, rgb(0.55, 0.55, 0.55), 1.2)
            }
        }
    }

    // MARK: Lumen — the player's lantern-beetle sentinel, facing up (+y)

    static func drawLumen(_ ctx: CGContext) {
        // Thorn spike barrel
        let spike = path([(20, 39), (22, 30), (18, 30)])
        linear(ctx, spike, [rgb(0.9, 0.95, 0.8), rgb(0.4, 0.45, 0.3)], CGPoint(x: 20, y: 39), CGPoint(x: 20, y: 30))
        stroke(ctx, spike, ink, 0.8)
        // Six short legs
        for (i, y) in ([24, 18, 12] as [CGFloat]).enumerated() {
            for s: CGFloat in [-1, 1] {
                line(ctx, (20 + s * 6, y), (20 + s * 13, y + CGFloat(1 - i) * 3), rgb(0.2, 0.18, 0.14), 1.4)
            }
        }
        // Glowing abdomen lantern at the rear
        let lantern = CGPath(ellipseIn: CGRect(x: 13, y: 3, width: 14, height: 13), transform: nil)
        radial(ctx, [rgb(1, 0.98, 0.8), rgb(1, 0.8, 0.35), rgb(0.6, 0.35, 0.1)], center: CGPoint(x: 19, y: 10), radius: 9,
               locations: [0, 0.5, 1], clip: lantern)
        for y: CGFloat in [7, 11] { line(ctx, (14, y), (26, y), rgb(0.5, 0.3, 0.1, 0.5), 0.7) }
        stroke(ctx, lantern, ink, 1)
        // Wing cases (elytra), split down the middle
        for s: CGFloat in [-1, 1] {
            let e = path([(20, 30), (20 + s * 9, 27), (20 + s * 10, 17), (20 + s * 6, 11), (20, 13)])
            linear(ctx, e, [rgb(0.25, 0.55, 0.45), rgb(0.08, 0.22, 0.18)], CGPoint(x: 20 + s * 4, y: 30), CGPoint(x: 20 + s * 10, y: 12))
            stroke(ctx, e, ink, 1.1)
            line(ctx, (20 + s * 3, 27), (20 + s * 6, 14), rgb(0.7, 1, 0.85, 0.4), 0.8)
            fill(ctx, circle(20 + s * 5.5, 22, 1.4), rgb(1, 0.85, 0.4))
        }
        // Head with compound eyes
        let headp = CGPath(ellipseIn: CGRect(x: 15, y: 28, width: 10, height: 6), transform: nil)
        fill(ctx, headp, rgb(0.12, 0.14, 0.12))
        for s: CGFloat in [-1, 1] { fill(ctx, circle(20 + s * 3.5, 31.5, 1.6), rgb(0.6, 0.9, 1)) }
    }

    static func drawLumenGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.5), rgb(1, 1, 1, 0)], center: CGPoint(x: 20, y: 9), radius: 10,
               locations: [0, 0.5, 1])
    }

    // MARK: Stiltmite — long-legged hunter of the patrol zone

    static func drawStiltmite(_ ctx: CGContext, frame: Int) {
        let c = CGPoint(x: 35, y: 35)
        // Six long jointed legs: up-and-out knees, feet far from the body
        let angles: [CGFloat] = [0.45, 1.25, 1.9, 2.7, 3.45, 4.25, 5.0, 5.75]
        for (i, a0) in angles.enumerated() where i % 4 != 3 {
            let a = a0 + (frame == (i % 2) ? 0.12 : -0.12)
            let knee = CGPoint(x: c.x + cos(a) * 17, y: c.y + sin(a) * 17 + 6)
            let foot = CGPoint(x: c.x + cos(a) * 32, y: c.y + sin(a) * 30 - 2)
            line(ctx, (c.x + cos(a) * 6, c.y + sin(a) * 6), (knee.x, knee.y), rgb(0.35, 0.35, 0.35), 2)
            line(ctx, (knee.x, knee.y), (foot.x, foot.y), rgb(0.6, 0.6, 0.6), 1.3)
            fill(ctx, circle(knee.x, knee.y, 1.4), rgb(0.2, 0.2, 0.2))
        }
        // Body: small cephalothorax and a ribbed abdomen with lantern markings
        let abd = CGPath(ellipseIn: CGRect(x: 26, y: 24, width: 18, height: 14), transform: nil)
        radial(ctx, [pale, mid, shade], center: CGPoint(x: 31, y: 33), radius: 13, locations: [0, 0.5, 1], clip: abd)
        stroke(ctx, abd, ink, 1.2)
        for x: CGFloat in [31, 35, 39] { line(ctx, (x, 25), (x, 37), rgb(0, 0, 0, 0.25), 0.8) }
        let ceph = CGPath(ellipseIn: CGRect(x: 29, y: 35, width: 12, height: 10), transform: nil)
        radial(ctx, [pale, shade], center: CGPoint(x: 33, y: 42), radius: 9, clip: ceph)
        stroke(ctx, ceph, ink, 1.1)
        fill(ctx, path([(32, 45), (35, 49), (38, 45)]), rgb(0.2, 0.2, 0.2))
    }

    static func drawStiltmiteGlow(_ ctx: CGContext) {
        for (x, y) in [(31.0, 31.0), (39.0, 31.0), (35.0, 28.0)] as [(CGFloat, CGFloat)] {
            radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: y), radius: 3.2)
        }
        for s: CGFloat in [-1, 1] { fill(ctx, circle(35 + s * 2.4, 42.5, 1.2), rgb(1, 1, 1)) }
    }

    // MARK: Sporedrop — a winged seed that plants pods as it falls (falls down -y)

    static func drawSporedrop(_ ctx: CGContext, frame: Int) {
        // Spinning seed wings
        let tilt: CGFloat = frame == 0 ? 1 : 0.45
        for s: CGFloat in [-1, 1] {
            let wing = CGMutablePath()
            wing.move(to: CGPoint(x: 20, y: 26))
            wing.addQuadCurve(to: CGPoint(x: 20 + s * 17 * tilt, y: 36), control: CGPoint(x: 20 + s * 14 * tilt, y: 26))
            wing.addQuadCurve(to: CGPoint(x: 20, y: 30), control: CGPoint(x: 20 + s * 6 * tilt, y: 37))
            wing.closeSubpath()
            fill(ctx, wing, rgb(0.9, 0.92, 0.85, 0.55))
            stroke(ctx, wing, rgb(0.3, 0.3, 0.28, 0.8), 0.7)
        }
        // Teardrop husk, pointing down
        let husk = CGMutablePath()
        husk.move(to: CGPoint(x: 20, y: 5))
        husk.addQuadCurve(to: CGPoint(x: 28, y: 22), control: CGPoint(x: 29, y: 10))
        husk.addQuadCurve(to: CGPoint(x: 12, y: 22), control: CGPoint(x: 20, y: 32))
        husk.addQuadCurve(to: CGPoint(x: 20, y: 5), control: CGPoint(x: 11, y: 10))
        radial(ctx, [pale, mid, shade], center: CGPoint(x: 17, y: 20), radius: 16, locations: [0, 0.5, 1], clip: husk)
        stroke(ctx, husk, ink, 1.2)
        for k in 0..<3 {
            line(ctx, (14 + CGFloat(k) * 3, 21), (19 + CGFloat(k) * 0.5, 8), rgb(0, 0, 0, 0.25), 0.7)
        }
        // Trailing rootlets
        for s: CGFloat in [-1, 0, 1] { line(ctx, (20 + s * 2, 6), (20 + s * 4, 1), rgb(0.4, 0.35, 0.3), 0.8) }
    }

    // MARK: Blightmoth — spreads blight along a row

    static func drawBlightmoth(_ ctx: CGContext, frame: Int) {
        let open: CGFloat = frame == 0 ? 1 : 0.62
        for s: CGFloat in [-1, 1] {
            // Forewing with an eye-spot
            let fw = CGMutablePath()
            fw.move(to: CGPoint(x: 30 + s * 3, y: 34))
            fw.addCurve(to: CGPoint(x: 30 + s * 28 * open, y: 48), control1: CGPoint(x: 30 + s * 12 * open, y: 50),
                        control2: CGPoint(x: 30 + s * 24 * open, y: 54))
            fw.addCurve(to: CGPoint(x: 30 + s * 3, y: 27), control1: CGPoint(x: 30 + s * 28 * open, y: 36),
                        control2: CGPoint(x: 30 + s * 14 * open, y: 26))
            fw.closeSubpath()
            radial(ctx, [pale, mid, shade], center: CGPoint(x: 30 + s * 16 * open, y: 44), radius: 20, locations: [0, 0.55, 1], clip: fw)
            stroke(ctx, fw, ink, 1.1)
            fill(ctx, CGPath(ellipseIn: CGRect(x: 30 + s * 17 * open - 4, y: 40, width: 8, height: 7), transform: nil), rgb(0.1, 0.08, 0.1))
            // Hindwing
            let hw = CGMutablePath()
            hw.move(to: CGPoint(x: 30 + s * 3, y: 26))
            hw.addCurve(to: CGPoint(x: 30 + s * 20 * open, y: 12), control1: CGPoint(x: 30 + s * 20 * open, y: 26),
                        control2: CGPoint(x: 30 + s * 24 * open, y: 16))
            hw.addCurve(to: CGPoint(x: 30 + s * 2, y: 18), control1: CGPoint(x: 30 + s * 14 * open, y: 6),
                        control2: CGPoint(x: 30 + s * 6, y: 12))
            hw.closeSubpath()
            linear(ctx, hw, [mid, shade], CGPoint(x: 30, y: 26), CGPoint(x: 30 + s * 20, y: 10))
            stroke(ctx, hw, ink, 1)
            // Wing veins
            line(ctx, (30 + s * 4, 31), (30 + s * 22 * open, 46), rgb(0, 0, 0, 0.3), 0.7)
        }
        // Furry body and feathered antennae
        let body = CGPath(ellipseIn: CGRect(x: 26.5, y: 12, width: 7, height: 26), transform: nil)
        linear(ctx, body, [rgb(0.5, 0.45, 0.4), rgb(0.15, 0.12, 0.1)], CGPoint(x: 27, y: 38), CGPoint(x: 33, y: 12))
        stroke(ctx, body, ink, 1)
        for y in stride(from: CGFloat(15), to: 34, by: 3.5) { line(ctx, (27.5, y), (32.5, y), rgb(0, 0, 0, 0.3), 0.6) }
        for s: CGFloat in [-1, 1] {
            line(ctx, (30, 37), (30 + s * 7, 46), rgb(0.35, 0.3, 0.25), 1)
            for k in 0..<4 {
                let t = CGFloat(k) / 4
                let p = (30 + s * 7 * t, 37 + 9 * t)
                line(ctx, p, (p.0 + s * 2, p.1 - 1), rgb(0.35, 0.3, 0.25), 0.6)
            }
        }
    }

    static func drawBlightmothGlow(_ ctx: CGContext) {
        for s: CGFloat in [-1, 1] {
            radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 30 + s * 17, y: 43.5), radius: 5)
        }
    }

    // MARK: Thorn, chitin shards

    static func drawThorn(_ ctx: CGContext) {
        let p = path([(4, 20), (6.5, 8), (5, 0), (3, 0), (1.5, 8)])
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.7)], center: CGPoint(x: 4, y: 14), radius: 10, clip: p)
    }

    static func drawChitin(_ ctx: CGContext, seed: Int) {
        var r = SplitMix(seed: UInt64(seed + 21))
        var pts: [(CGFloat, CGFloat)] = []
        let n = 4 + seed % 3
        for k in 0..<n {
            let a = CGFloat(k) / CGFloat(n) * 2 * .pi + CGFloat(r.unit()) * 0.6
            let rad = 3.5 + CGFloat(r.unit()) * 6
            pts.append((10 + cos(a) * rad, 10 + sin(a) * rad * 0.7))
        }
        let p = path(pts)
        linear(ctx, p, [pale, mid, shade], CGPoint(x: 3, y: 16), CGPoint(x: 17, y: 4))
        stroke(ctx, p, ink, 0.8)
    }

    // MARK: Logo

    static func drawLogo(_ ctx: CGContext) {
        let font = CTFontCreateWithName("AvenirNextCondensed-Heavy" as CFString, 200, nil)
        let attr = NSAttributedString(string: "CENTIPEDE", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTKernAttributeName as String): 14
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let w = CTLineGetTypographicBounds(line, nil, nil, nil)
        let origin = CGPoint(x: (1200 - CGFloat(w)) / 2 + 7, y: 66)
        // Creeping tendrils beneath the letters
        let tendrilCount = 7
        let span = max(CGFloat(w) - 70, 100)
        for k in 0..<tendrilCount {
            let x0 = origin.x + CGFloat(k) * (span / CGFloat(tendrilCount - 1))
            let v = CGMutablePath()
            v.move(to: CGPoint(x: x0, y: 70))
            v.addCurve(to: CGPoint(x: x0 + 70, y: 20), control1: CGPoint(x: x0 + 10, y: 30), control2: CGPoint(x: x0 + 60, y: 60))
            stroke(ctx, v, rgb(0.4, 1, 0.6, 0.45), 4)
        }
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setLineJoin(.round)
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(18)
        ctx.setStrokeColor(rgb(0.35, 1, 0.6, 0.3))
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        ctx.setLineWidth(8)
        ctx.setStrokeColor(rgb(0.04, 0.06, 0.04, 1))
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        ctx.restoreGState()

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.clip)
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(1, 1, 0.92), rgb(0.85, 1, 0.6), rgb(0.25, 0.75, 0.45), rgb(0.85, 0.55, 1), rgb(1, 0.9, 0.7)] as CFArray,
                           locations: [0, 0.36, 0.52, 0.7, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 215), end: CGPoint(x: 0, y: 66), options: [])
        // Chitin ridges across the letters
        ctx.setFillColor(rgb(0.04, 0.08, 0.04, 0.45))
        for k in 0..<5 { ctx.fill(CGRect(x: 0, y: 94 + CGFloat(k) * 9, width: 1200, height: 2.2)) }
        ctx.restoreGState()

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(1.6)
        ctx.setStrokeColor(rgb(1, 1, 1, 0.7))
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }
}

/// Tiny deterministic generator for art.
struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 1 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
