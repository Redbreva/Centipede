import AppKit
import CoreGraphics
import CoreText

struct AtlasRect {
    /// u0, vTop, u1, vBottom
    var uv: SIMD4<Float>
    var pixelSize: CGSize
}

struct Glyph {
    var rect: AtlasRect
    var advance: CGFloat
    var cell: CGSize
    var descentPad: CGFloat
    var pad: CGFloat
}

enum FontStyle: Int, CaseIterable {
    case display, body, mono, pixel

    var names: [String] {
        switch self {
        case .display: return ["AvenirNextCondensed-Heavy", "Futura-CondensedExtraBold", "HelveticaNeue-CondensedBlack"]
        case .body: return ["AvenirNextCondensed-DemiBold", "AvenirNext-DemiBold", "HelveticaNeue-Medium"]
        case .mono, .pixel: return ["Menlo-Bold", "Monaco"]
        }
    }

    var pixelSize: CGFloat { 72 }
}

/// Builds the single texture atlas holding every sprite and font glyph, all drawn in code.
final class Atlas {
    let width = 4096
    let height = 4096
    private(set) var pixels: [UInt8] = []
    private(set) var rects: [String: AtlasRect] = [:]
    private(set) var glyphs: [FontStyle: [Character: Glyph]] = [:]
    private(set) var fontMetrics: [FontStyle: (ascent: CGFloat, descent: CGFloat)] = [:]

    private struct Job {
        var name: String
        var w: Int
        var h: Int
        var draw: (CGContext) -> Void
    }

    func rect(_ name: String) -> AtlasRect {
        if let r = rects[name] { return r }
        return rects["white"]!
    }

    static func build() -> Atlas {
        let a = Atlas()
        a.assemble()
        return a
    }

    private func assemble() {
        var jobs: [Job] = []
        func add(_ name: String, _ w: Int, _ h: Int, design: CGSize? = nil, _ draw: @escaping (CGContext) -> Void) {
            jobs.append(Job(name: name, w: w, h: h, draw: { ctx in
                if let design {
                    ctx.scaleBy(x: CGFloat(w) / design.width, y: CGFloat(h) / design.height)
                }
                draw(ctx)
            }))
        }

        Art.register(add)

        // Glyphs
        for style in FontStyle.allCases {
            let extra: [UInt32] = [0x2190, 0x2191, 0x2192, 0x2193, 0xB7, 0x2013, 0x2014, 0x203A, 0x00D7, 0x2715, 0x25A1, 0x25CB, 0x25B3]
            if style == .pixel {
                fontMetrics[style] = (64, 0)
                let pad: CGFloat = 4
                let px: CGFloat = 8
                let w = 72, h = 72
                for scalar in Array(32...126).map(UInt32.init) + extra {
                    let ch = Character(UnicodeScalar(scalar)!)
                    let key = Character(String(ch).uppercased())
                    let rows = Atlas.pixelBitmap[ch] ?? Atlas.pixelBitmap[key] ?? []
                    let name = "glyph.\(style.rawValue).\(scalar)"
                    glyphs[style, default: [:]][ch] = Glyph(
                        rect: AtlasRect(uv: .zero, pixelSize: .zero),
                        advance: 64,
                        cell: CGSize(width: w, height: h),
                        descentPad: pad,
                        pad: pad
                    )
                    jobs.append(Job(name: name, w: w, h: h, draw: { ctx in
                        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
                        for (r, bits) in rows.prefix(8).enumerated() {
                            for c in 0..<8 where (bits & (0x80 >> c)) != 0 {
                                ctx.fill(CGRect(x: pad + CGFloat(c) * px, y: pad + CGFloat(7 - r) * px, width: px, height: px))
                            }
                        }
                    }))
                }
                continue
            }

            let font = Atlas.font(style)
            let ascent = CTFontGetAscent(font), descent = CTFontGetDescent(font)
            fontMetrics[style] = (ascent, descent)
            let pad: CGFloat = 6
            for scalar in Array(32...126).map(UInt32.init) + extra {
                let ch = Character(UnicodeScalar(scalar)!)
                let str = String(ch)
                let attr = NSAttributedString(string: str, attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 1, green: 1, blue: 1, alpha: 1)
                ])
                let line = CTLineCreateWithAttributedString(attr)
                let adv = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
                let w = Int(ceil(adv + pad * 2)), h = Int(ceil(ascent + descent + pad * 2))
                let name = "glyph.\(style.rawValue).\(scalar)"
                glyphs[style, default: [:]][ch] = Glyph(rect: AtlasRect(uv: .zero, pixelSize: .zero), advance: adv,
                                                         cell: CGSize(width: w, height: h), descentPad: descent + pad, pad: pad)
                jobs.append(Job(name: name, w: w, h: h, draw: { ctx in
                    ctx.textMatrix = .identity
                    ctx.textPosition = CGPoint(x: pad, y: pad + descent)
                    CTLineDraw(line, ctx)
                }))
            }
        }

        // Shelf packing, tallest first.
        let order = jobs.indices.sorted { jobs[$0].h > jobs[$1].h }
        var placed = [Int: (Int, Int)]()
        var x = 0, y = 0, shelf = 0
        let gap = 4
        for i in order {
            let j = jobs[i]
            if x + j.w + gap > width {
                x = 0
                y += shelf + gap
                shelf = 0
            }
            precondition(y + j.h <= height, "Atlas overflow")
            placed[i] = (x, y)
            x += j.w + gap
            shelf = max(shelf, j.h)
        }

        // Draw. Memory row 0 is the top of the image; packing coordinates count from the top too.
        pixels = [UInt8](repeating: 0, count: width * height * 4)
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        pixels.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: cs,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)
            ctx.interpolationQuality = .high
            for (i, j) in jobs.enumerated() {
                guard let (px, pyTop) = placed[i] else { continue }
                let cgY = height - pyTop - j.h
                ctx.saveGState()
                let isPixel = j.name.hasPrefix("glyph.\(FontStyle.pixel.rawValue).") || j.name.hasPrefix("pix")
                ctx.setAllowsAntialiasing(!isPixel)
                ctx.setShouldAntialias(!isPixel)
                ctx.translateBy(x: CGFloat(px), y: CGFloat(cgY))
                ctx.clip(to: CGRect(x: 0, y: 0, width: j.w, height: j.h))
                j.draw(ctx)
                ctx.restoreGState()
                let uv = SIMD4<Float>(Float(px) / Float(width), Float(pyTop) / Float(height),
                                      Float(px + j.w) / Float(width), Float(pyTop + j.h) / Float(height))
                let r = AtlasRect(uv: uv, pixelSize: CGSize(width: j.w, height: j.h))
                if j.name.hasPrefix("glyph.") {
                    let parts = j.name.split(separator: ".")
                    if let st = FontStyle(rawValue: Int(parts[1])!), let sc = UInt32(parts[2]),
                       let us = UnicodeScalar(sc) {
                        glyphs[st]?[Character(us)]?.rect = r
                    }
                } else {
                    rects[j.name] = r
                }
            }
        }
    }

    static func font(_ style: FontStyle) -> CTFont {
        for n in style.names {
            let f = CTFontCreateWithName(n as CFString, style.pixelSize, nil)
            if (CTFontCopyPostScriptName(f) as String) == n { return f }
        }
        return CTFontCreateUIFontForLanguage(.emphasizedSystem, style.pixelSize, nil)!
    }

    /// Bold 8x8 classic arcade bitmap font (top-to-bottom rows, MSB = leftmost pixel).
    private static let pixelBitmap: [Character: [UInt8]] = [
        " ": [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00],
        "A": [0x3C, 0x66, 0xC3, 0xC3, 0xFF, 0xC3, 0xC3, 0x00],
        "B": [0xFC, 0xC6, 0xC6, 0xFC, 0xC6, 0xC6, 0xFC, 0x00],
        "C": [0x7E, 0xC3, 0xC0, 0xC0, 0xC0, 0xC3, 0x7E, 0x00],
        "D": [0xF8, 0xCC, 0xC6, 0xC6, 0xC6, 0xCC, 0xF8, 0x00],
        "E": [0xFE, 0xC0, 0xC0, 0xF8, 0xC0, 0xC0, 0xFE, 0x00],
        "F": [0xFE, 0xC0, 0xC0, 0xF8, 0xC0, 0xC0, 0xC0, 0x00],
        "G": [0x7E, 0xC3, 0xC0, 0xCF, 0xC3, 0xC3, 0x7E, 0x00],
        "H": [0xC3, 0xC3, 0xC3, 0xFF, 0xC3, 0xC3, 0xC3, 0x00],
        "I": [0x7E, 0x18, 0x18, 0x18, 0x18, 0x18, 0x7E, 0x00],
        "J": [0x1E, 0x0C, 0x0C, 0x0C, 0xCC, 0xCC, 0x78, 0x00],
        "K": [0xC6, 0xCC, 0xD8, 0xF0, 0xD8, 0xCC, 0xC6, 0x00],
        "L": [0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xFE, 0x00],
        "M": [0xC3, 0xE7, 0xFF, 0xDB, 0xC3, 0xC3, 0xC3, 0x00],
        "N": [0xC3, 0xE3, 0xF3, 0xDB, 0xCF, 0xC7, 0xC3, 0x00],
        "O": [0x7E, 0xC3, 0xC3, 0xC3, 0xC3, 0xC3, 0x7E, 0x00],
        "P": [0xFC, 0xC6, 0xC6, 0xFC, 0xC0, 0xC0, 0xC0, 0x00],
        "Q": [0x7E, 0xC3, 0xC3, 0xC3, 0xDB, 0xCE, 0x7B, 0x00],
        "R": [0xFC, 0xC6, 0xC6, 0xFC, 0xD8, 0xCC, 0xC6, 0x00],
        "S": [0x7E, 0xC3, 0xC0, 0x7E, 0x03, 0xC3, 0x7E, 0x00],
        "T": [0xFF, 0x18, 0x18, 0x18, 0x18, 0x18, 0x18, 0x00],
        "U": [0xC3, 0xC3, 0xC3, 0xC3, 0xC3, 0xC3, 0x7E, 0x00],
        "V": [0xC3, 0xC3, 0xC3, 0xC3, 0x66, 0x3C, 0x18, 0x00],
        "W": [0xC3, 0xC3, 0xC3, 0xDB, 0xFF, 0xE7, 0xC3, 0x00],
        "X": [0xC3, 0x66, 0x3C, 0x18, 0x3C, 0x66, 0xC3, 0x00],
        "Y": [0xC3, 0x66, 0x3C, 0x18, 0x18, 0x18, 0x18, 0x00],
        "Z": [0xFE, 0x06, 0x0C, 0x18, 0x30, 0x60, 0xFE, 0x00],
        "0": [0x7E, 0xC7, 0xCF, 0xDB, 0xF3, 0xE3, 0x7E, 0x00],
        "1": [0x18, 0x38, 0x18, 0x18, 0x18, 0x18, 0x7E, 0x00],
        "2": [0x7E, 0xC3, 0x06, 0x3C, 0x60, 0xC0, 0xFF, 0x00],
        "3": [0x7E, 0xC3, 0x03, 0x3E, 0x03, 0xC3, 0x7E, 0x00],
        "4": [0x0C, 0x1C, 0x3C, 0x6C, 0xFF, 0x0C, 0x0C, 0x00],
        "5": [0xFF, 0xC0, 0xFC, 0x06, 0x03, 0xC6, 0x7C, 0x00],
        "6": [0x3E, 0x60, 0xC0, 0xFE, 0xC3, 0xC3, 0x7E, 0x00],
        "7": [0xFF, 0x03, 0x06, 0x0C, 0x18, 0x18, 0x18, 0x00],
        "8": [0x7E, 0xC3, 0xC3, 0x7E, 0xC3, 0xC3, 0x7E, 0x00],
        "9": [0x7E, 0xC3, 0xC3, 0x7F, 0x03, 0x06, 0x7C, 0x00],
        ":": [0x00, 0x18, 0x18, 0x00, 0x18, 0x18, 0x00, 0x00],
        ".": [0x00, 0x00, 0x00, 0x00, 0x00, 0x18, 0x18, 0x00],
        ",": [0x00, 0x00, 0x00, 0x00, 0x00, 0x18, 0x18, 0x30],
        "-": [0x00, 0x00, 0x00, 0x7E, 0x00, 0x00, 0x00, 0x00],
        "–": [0x00, 0x00, 0x00, 0x7E, 0x00, 0x00, 0x00, 0x00],
        "—": [0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0x00],
        "!": [0x18, 0x18, 0x18, 0x18, 0x00, 0x18, 0x18, 0x00],
        "?": [0x7E, 0xC3, 0x06, 0x1C, 0x18, 0x00, 0x18, 0x00],
        "/": [0x03, 0x06, 0x0C, 0x18, 0x30, 0x60, 0xC0, 0x00],
        "+": [0x00, 0x18, 0x18, 0x7E, 0x18, 0x18, 0x00, 0x00],
        "×": [0x00, 0x66, 0x3C, 0x18, 0x3C, 0x66, 0x00, 0x00],
        "'": [0x18, 0x18, 0x30, 0x00, 0x00, 0x00, 0x00, 0x00],
        "(": [0x0C, 0x18, 0x30, 0x30, 0x30, 0x18, 0x0C, 0x00],
        ")": [0x30, 0x18, 0x0C, 0x0C, 0x0C, 0x18, 0x30, 0x00],
        "›": [0x30, 0x18, 0x0C, 0x06, 0x0C, 0x18, 0x30, 0x00],
        "·": [0x00, 0x00, 0x00, 0x18, 0x00, 0x00, 0x00, 0x00],
        "←": [0x00, 0x18, 0x30, 0x7E, 0x30, 0x18, 0x00, 0x00],
        "↑": [0x18, 0x3C, 0x7E, 0x18, 0x18, 0x18, 0x18, 0x00],
        "→": [0x00, 0x18, 0x0C, 0x7E, 0x0C, 0x18, 0x00, 0x00],
        "↓": [0x18, 0x18, 0x18, 0x18, 0x7E, 0x3C, 0x18, 0x00],
        "✕": [0x00, 0x66, 0x3C, 0x18, 0x3C, 0x66, 0x00, 0x00],
        "□": [0xFF, 0x81, 0x81, 0x81, 0x81, 0x81, 0xFF, 0x00],
        "○": [0x3C, 0x42, 0x81, 0x81, 0x81, 0x42, 0x3C, 0x00],
        "△": [0x18, 0x24, 0x42, 0x42, 0x81, 0x81, 0xFF, 0x00],
    ]
}
