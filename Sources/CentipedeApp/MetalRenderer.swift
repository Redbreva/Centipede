import AppKit
import CentipedeCore
import Foundation
import Metal
import MetalKit
import simd

@MainActor
public final class MetalRenderer: NSObject {
    public let device: MTLDevice
    private let commandQueue: MTLCommandQueue

    private let sceneTexture: MTLTexture
    private let scenePipeline: MTLRenderPipelineState
    private let postPipeline: MTLRenderPipelineState

    private var sceneVertices: [SceneVertex] = []
    private var startTime: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()

    public var displayMode: DisplayMode = .phosphorHD
    public var isMuted: Bool = false
    public var activeGlyphStyle: InputGlyphStyle = .keyboardMouse
    public var connectedControllerName: String?

    public init?(device: MTLDevice, colorPixelFormat: MTLPixelFormat) {
        self.device = device
        guard let queue = device.makeCommandQueue() else { return nil }
        self.commandQueue = queue

        let library: MTLLibrary
        do {
            library = try device.makeLibrary(source: MetalShaderSource.source, options: nil)
        } catch {
            NSLog("Centipede Metal shader compile error: \(error)")
            return nil
        }

        // Offscreen 1440x1536 (exact 2x Retina of 720x768 15:16 vertical grid)
        let texDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: 1440,
            height: 1536,
            mipmapped: false
        )
        texDesc.usage = [.renderTarget, .shaderRead]
        texDesc.storageMode = .private
        guard let offscreenTex = device.makeTexture(descriptor: texDesc) else { return nil }
        self.sceneTexture = offscreenTex

        let sceneDesc = MTLRenderPipelineDescriptor()
        sceneDesc.vertexFunction = library.makeFunction(name: "sceneVertex")
        sceneDesc.fragmentFunction = library.makeFunction(name: "sceneFragment")
        sceneDesc.colorAttachments[0].pixelFormat = .rgba16Float
        sceneDesc.colorAttachments[0].isBlendingEnabled = true
        sceneDesc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        sceneDesc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        sceneDesc.colorAttachments[0].sourceAlphaBlendFactor = .one
        sceneDesc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

        let postDesc = MTLRenderPipelineDescriptor()
        postDesc.vertexFunction = library.makeFunction(name: "postVertex")
        postDesc.fragmentFunction = library.makeFunction(name: "postFragment")
        postDesc.colorAttachments[0].pixelFormat = colorPixelFormat

        do {
            self.scenePipeline = try device.makeRenderPipelineState(descriptor: sceneDesc)
            self.postPipeline = try device.makeRenderPipelineState(descriptor: postDesc)
        } catch {
            NSLog("Centipede pipeline creation error: \(error)")
            return nil
        }

        super.init()
        sceneVertices.reserveCapacity(16_000)
    }

    public static func playfieldRect(in bounds: CGRect) -> CGRect {
        guard bounds.width > 0 && bounds.height > 0 else { return .zero }
        let targetAspect: CGFloat = 15.0 / 16.0
        let viewAspect = bounds.width / bounds.height
        if viewAspect > targetAspect {
            let h = bounds.height
            let w = h * targetAspect
            return CGRect(x: bounds.midX - w * 0.5, y: bounds.minY, width: w, height: h)
        } else {
            let w = bounds.width
            let h = w / targetAspect
            return CGRect(x: bounds.minX, y: bounds.midY - h * 0.5, width: w, height: h)
        }
    }

    public func render(engine: GameEngine, in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let renderPassDesc = view.currentRenderPassDescriptor,
              let commandBuffer = commandQueue.makeCommandBuffer()
        else { return }

        let now = Float(CFAbsoluteTimeGetCurrent() - startTime)
        buildFrameGeometry(engine: engine, time: now)

        let pass1Desc = MTLRenderPassDescriptor()
        pass1Desc.colorAttachments[0].texture = sceneTexture
        pass1Desc.colorAttachments[0].loadAction = .clear
        let sky = engine.currentPalette.sky
        pass1Desc.colorAttachments[0].clearColor = MTLClearColor(
            red: Double(sky.r),
            green: Double(sky.g),
            blue: Double(sky.b),
            alpha: 1.0
        )
        pass1Desc.colorAttachments[0].storeAction = .store

        if let enc1 = commandBuffer.makeRenderCommandEncoder(descriptor: pass1Desc) {
            if !sceneVertices.isEmpty {
                enc1.setRenderPipelineState(scenePipeline)
                let byteLen = sceneVertices.count * MemoryLayout<SceneVertex>.stride
                if let vb = device.makeBuffer(bytes: sceneVertices, length: byteLen, options: .storageModeShared) {
                    enc1.setVertexBuffer(vb, offset: 0, index: 0)
                    enc1.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: sceneVertices.count)
                }
            }
            enc1.endEncoding()
        }

        if let enc2 = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDesc) {
            let drawableSize = view.drawableSize
            let pf = Self.playfieldRect(in: CGRect(origin: .zero, size: drawableSize))
            let destRect = SIMD4<Float>(
                Float(pf.minX / max(1, drawableSize.width)),
                Float(pf.minY / max(1, drawableSize.height)),
                Float(pf.width / max(1, drawableSize.width)),
                Float(pf.height / max(1, drawableSize.height))
            )
            let isHit: Float
            if case .playerHit = engine.phase {
                isHit = 0.75
            } else {
                isHit = 0.0
            }
            var uniforms = PostUniforms(
                destRect: destRect,
                displayMode: Int32(displayMode.rawValue),
                time: now,
                flash: isHit
            )
            enc2.setRenderPipelineState(postPipeline)
            enc2.setFragmentTexture(sceneTexture, index: 0)
            enc2.setFragmentBytes(&uniforms, length: MemoryLayout<PostUniforms>.stride, index: 0)
            enc2.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            enc2.endEncoding()
        }

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    // MARK: - Scene Geometry Construction

    private func buildFrameGeometry(engine: GameEngine, time: Float) {
        sceneVertices.removeAll(keepingCapacity: true)

        let palette = engine.currentPalette
        let shakeMag = Float(engine.screenShake)
        let shakeX = shakeMag > 0.05 ? sinf(time * 95.0) * shakeMag : 0
        let shakeY = shakeMag > 0.05 ? cosf(time * 112.0) * shakeMag * 0.7 : 0
        let shake = SIMD2<Float>(shakeX, shakeY)

        // Subtle player-zone boundary hint
        let zoneY = Float(GridSpec.playerZoneMinRow) * Float(GridSpec.tileSize)
        addLine(
            a: SIMD2<Float>(0, zoneY),
            b: SIMD2<Float>(Float(GridSpec.width), zoneY),
            thickness: 1.0,
            color: palette.hudAccent.withAlpha(0.14)
        )

        // 1. Mushrooms
        drawMushrooms(engine: engine, palette: palette, shake: shake, time: time)

        // 2. Darts
        drawDarts(engine: engine, palette: palette, shake: shake)

        // 3. Centipede Segments
        drawCentipede(engine: engine, palette: palette, shake: shake, time: time)

        // 4. Flea, Spider, Scorpion
        drawFlea(engine: engine, palette: palette, shake: shake)
        drawSpider(engine: engine, palette: palette, shake: shake)
        drawScorpion(engine: engine, palette: palette, shake: shake)

        // 5. Player Bug Blaster
        switch engine.phase {
        case .playing, .regeneratingMushrooms, .waveTransition:
            drawPlayerBlaster(pos: SIMD2<Float>(Float(engine.playerPos.x), Float(engine.playerPos.y)) + shake, palette: palette, scale: 1.0)
        default:
            break
        }

        // 6. Sparks & Floating Score Popups
        drawSparks(engine: engine, shake: shake)
        drawFloatingScores(engine: engine, shake: shake)

        // 7. HUD & Status Strip
        drawHUD(engine: engine, palette: palette, time: time)

        // 8. Overlays
        switch engine.phase {
        case .title:
            drawTitleOverlay(engine: engine, palette: palette, time: time)
        case let .highScoreEntry(state):
            drawHighScoreEntryOverlay(state: state, palette: palette, time: time)
        case .gameOver:
            drawGameOverOverlay(engine: engine, palette: palette, time: time)
        default:
            break
        }

        if engine.isPaused {
            drawPauseOverlay(engine: engine, palette: palette)
        }
    }

    private func drawMushrooms(engine: GameEngine, palette: ArcadePalette, shake: SIMD2<Float>, time: Float) {
        let pulse = 0.9 + 0.25 * sinf(time * 12.0)

        for row in GridSpec.fieldMinRow...GridSpec.fieldMaxRow {
            for col in 0..<GridSpec.cols {
                guard let mush = engine.grid[row][col] else { continue }
                let center = GridSpec.tileCenter(col: col, row: row)
                let cx = Float(center.x) + shake.x
                let cy = Float(center.y) + shake.y

                let capColor = mush.isPoisoned ? palette.poisonedCap.scaled(1.2 * pulse) : palette.mushroomCap.scaled(1.12)
                let stemColor = mush.isPoisoned ? palette.poisonedStem.scaled(1.18) : palette.mushroomStem.scaled(1.1)

                // Draw mushroom cap + stem eroded from bottom upward as HP drops (4 -> 1)
                // Full height = 20 px inside 24x24 tile
                let capW: Float = 19.0
                let capH: Float = mush.hp == 1 ? 5.0 : 8.5

                // Rounded arcade cap silhouette
                addRect(x: cx - capW * 0.5, y: cy - 6.0, w: capW, h: capH, color: capColor)
                addRect(x: cx - capW * 0.34, y: cy - 9.0, w: capW * 0.68, h: 3.5, color: capColor)

                // Inner stem (eroded according to hp)
                if mush.hp >= 2 {
                    let stemH: Float = mush.hp == 4 ? 7.5 : (mush.hp == 3 ? 5.0 : 2.5)
                    addRect(x: cx - 4.5, y: cy + 2.5, w: 9.0, h: stemH, color: stemColor)
                }

                // Bright highlight dot on poisoned mushrooms
                if mush.isPoisoned {
                    addRect(x: cx - 2.0, y: cy - 6.0, w: 4.0, h: 3.0, color: ColorRGBA.white.scaled(1.3))
                }
            }
        }
    }

    private func drawDarts(engine: GameEngine, palette: ArcadePalette, shake: SIMD2<Float>) {
        let col = palette.dartColor.scaled(1.35)
        for dart in engine.darts {
            let x = Float(dart.pos.x) + shake.x
            let y = Float(dart.pos.y) + shake.y
            addRect(x: x - 1.8, y: y - 9.0, w: 3.6, h: 16.0, color: col)
            addRect(x: x - 1.0, y: y - 11.0, w: 2.0, h: 5.0, color: ColorRGBA.white.scaled(1.4))
        }
    }

    private func drawCentipede(engine: GameEngine, palette: ArcadePalette, shake: SIMD2<Float>, time: Float) {
        let headCol = palette.centipedeHead.scaled(1.22)
        let bodyCol = palette.centipedeBody.scaled(1.15)
        let legCol = palette.centipedeLegs.scaled(1.15)

        // Draw body segments first, heads on top
        for passHeads in [false, true] {
            for seg in engine.segments where seg.isHead == passHeads {
                let p = seg.pos
                let cx = Float(p.x) + shake.x
                let cy = Float(p.y) + shake.y
                let radius: Float = seg.isHead ? 10.2 : 9.4

                // Wiggly articulated legs on both sides
                let wiggle = sinf(Float(seg.legPhase)) * 3.0
                let legLen: Float = 5.5
                addLine(a: SIMD2<Float>(cx - radius * 0.7, cy - 3), b: SIMD2<Float>(cx - radius - legLen, cy - 5 + wiggle), thickness: 2.0, color: legCol)
                addLine(a: SIMD2<Float>(cx + radius * 0.7, cy - 3), b: SIMD2<Float>(cx + radius + legLen, cy - 5 - wiggle), thickness: 2.0, color: legCol)
                addLine(a: SIMD2<Float>(cx - radius * 0.7, cy + 3), b: SIMD2<Float>(cx - radius - legLen, cy + 5 - wiggle), thickness: 2.0, color: legCol)
                addLine(a: SIMD2<Float>(cx + radius * 0.7, cy + 3), b: SIMD2<Float>(cx + radius + legLen, cy + 5 + wiggle), thickness: 2.0, color: legCol)

                // Segmented body oval
                let segColor = seg.isHead ? headCol : bodyCol
                addDisc(center: SIMD2<Float>(cx, cy), radius: radius, segments: 14, color: segColor)

                // Crisp dorsal highlight
                addDisc(center: SIMD2<Float>(cx, cy - 2.0), radius: radius * 0.45, segments: 10, color: ColorRGBA.white.withAlpha(0.28))

                if seg.isHead {
                    // Glowing Atari eyes facing movement direction
                    let dx = Float(seg.dirX)
                    let eyeColor = ColorRGBA(hex: 0xFFFFFF).scaled(1.35)
                    let pupilColor = ColorRGBA(hex: 0x111122)
                    let ex = cx + dx * 4.2
                    addRect(x: ex - 2.4, y: cy - 5.2, w: 4.5, h: 4.0, color: eyeColor)
                    addRect(x: ex - 2.4, y: cy + 1.2, w: 4.5, h: 4.0, color: eyeColor)
                    addRect(x: ex + dx * 0.8 - 1.0, y: cy - 4.0, w: 2.0, h: 2.0, color: pupilColor)
                    addRect(x: ex + dx * 0.8 - 1.0, y: cy + 2.0, w: 2.0, h: 2.0, color: pupilColor)

                    // Mandibles
                    let pinch = sinf(time * 18.0) * 1.5
                    addLine(a: SIMD2<Float>(cx + dx * radius, cy - 3), b: SIMD2<Float>(cx + dx * (radius + 4.5), cy - 4.5 + pinch), thickness: 2.0, color: legCol)
                    addLine(a: SIMD2<Float>(cx + dx * radius, cy + 3), b: SIMD2<Float>(cx + dx * (radius + 4.5), cy + 4.5 - pinch), thickness: 2.0, color: legCol)
                }
            }
        }
    }

    private func drawFlea(engine: GameEngine, palette: ArcadePalette, shake: SIMD2<Float>) {
        guard let fl = engine.flea else { return }
        let cx = Float(fl.pos.x) + shake.x
        let cy = Float(fl.pos.y) + shake.y
        let col = palette.fleaColor.scaled(1.22)
        let wing = sinf(Float(fl.wingPhase)) * 5.0

        // Wings & body
        addTriangle(SIMD2<Float>(cx, cy - 6), SIMD2<Float>(cx - 14, cy - 2 + wing), SIMD2<Float>(cx - 4, cy + 4), color: palette.centipedeLegs.scaled(1.15))
        addTriangle(SIMD2<Float>(cx, cy - 6), SIMD2<Float>(cx + 14, cy - 2 + wing), SIMD2<Float>(cx + 4, cy + 4), color: palette.centipedeLegs.scaled(1.15))
        addDisc(center: SIMD2<Float>(cx, cy), radius: 8.5, segments: 12, color: col)
        addRect(x: cx - 4.5, y: cy + 1, w: 3, h: 3, color: ColorRGBA.white.scaled(1.3))
        addRect(x: cx + 1.5, y: cy + 1, w: 3, h: 3, color: ColorRGBA.white.scaled(1.3))
    }

    private func drawSpider(engine: GameEngine, palette: ArcadePalette, shake: SIMD2<Float>) {
        guard let sp = engine.spider else { return }
        let cx = Float(sp.pos.x) + shake.x
        let cy = Float(sp.pos.y) + shake.y
        let col = palette.spiderColor.scaled(1.22)

        // 8 articulated scuttling spider legs (4 per side)
        for side: Float in [-1.0, 1.0] {
            for i in 0..<4 {
                let offset = Float(i) * 0.9
                let lift = sinf(Float(sp.legPhase) + offset) * 4.5
                let baseY = cy - 4.0 + Float(i) * 2.8
                let knee = SIMD2<Float>(cx + side * 12.0, baseY - 6.0 + lift)
                let foot = SIMD2<Float>(cx + side * 18.0, baseY + 6.0 - lift * 0.6)
                addLine(a: SIMD2<Float>(cx + side * 6.0, baseY), b: knee, thickness: 2.2, color: col)
                addLine(a: knee, b: foot, thickness: 2.0, color: palette.centipedeLegs.scaled(1.1))
            }
        }

        // Spider abdomen & head
        addDisc(center: SIMD2<Float>(cx, cy), radius: 9.0, segments: 12, color: col)
        addRect(x: cx - 4.5, y: cy - 3.0, w: 3.0, h: 3.0, color: ColorRGBA.white.scaled(1.35))
        addRect(x: cx + 1.5, y: cy - 3.0, w: 3.0, h: 3.0, color: ColorRGBA.white.scaled(1.35))
    }

    private func drawScorpion(engine: GameEngine, palette: ArcadePalette, shake: SIMD2<Float>) {
        guard let sc = engine.scorpion else { return }
        let cx = Float(sc.pos.x) + shake.x
        let cy = Float(sc.pos.y) + shake.y
        let dir: Float = sc.vx >= 0 ? 1.0 : -1.0
        let col = palette.scorpionColor.scaled(1.25)
        let accent = palette.hudAccent.scaled(1.15)

        // Body
        addRect(x: cx - 12, y: cy - 5, w: 24, h: 10, color: col)

        // Pincers at front
        let pinch = sinf(Float(sc.animPhase)) * 2.5
        addLine(a: SIMD2<Float>(cx + dir * 11, cy - 3), b: SIMD2<Float>(cx + dir * 20, cy - 7 + pinch), thickness: 2.6, color: accent)
        addLine(a: SIMD2<Float>(cx + dir * 11, cy + 3), b: SIMD2<Float>(cx + dir * 20, cy + 7 - pinch), thickness: 2.6, color: accent)

        // Curved stinger tail at rear
        let tailBase = SIMD2<Float>(cx - dir * 10, cy - 4)
        let tailMid = SIMD2<Float>(cx - dir * 16, cy - 13)
        let tailTip = SIMD2<Float>(cx - dir * 7, cy - 16 + pinch * 0.5)
        addLine(a: tailBase, b: tailMid, thickness: 2.8, color: col)
        addLine(a: tailMid, b: tailTip, thickness: 2.6, color: ColorRGBA.white.scaled(1.35))

        // Walking legs
        for i in 0..<3 {
            let lx = cx - 7 + Float(i) * 7
            let step = sinf(Float(sc.animPhase) + Float(i) * 1.4) * 3.0
            addLine(a: SIMD2<Float>(lx, cy + 5), b: SIMD2<Float>(lx + step, cy + 11), thickness: 2.0, color: accent)
        }
    }

    private func drawPlayerBlaster(pos: SIMD2<Float>, palette: ArcadePalette, scale: Float) {
        let body = palette.playerBody.scaled(1.2)
        let core = palette.dartColor.scaled(1.2)
        let wing = palette.hudAccent.scaled(1.1)

        // Classic Bug Blaster silhouette: nose cone + body + flared stabilizers + glowing cannon core
        let nose = SIMD2<Float>(pos.x, pos.y - 11.5 * scale)
        let leftWing = SIMD2<Float>(pos.x - 10.5 * scale, pos.y + 8.5 * scale)
        let rightWing = SIMD2<Float>(pos.x + 10.5 * scale, pos.y + 8.5 * scale)
        let tail = SIMD2<Float>(pos.x, pos.y + 5.0 * scale)

        addTriangle(nose, leftWing, tail, color: body)
        addTriangle(nose, tail, rightWing, color: body)
        addRect(x: pos.x - 2.2 * scale, y: pos.y - 4.0 * scale, w: 4.4 * scale, h: 7.0 * scale, color: core)
        addRect(x: pos.x - 9.0 * scale, y: pos.y + 4.5 * scale, w: 3.5 * scale, h: 4.0 * scale, color: wing)
        addRect(x: pos.x + 5.5 * scale, y: pos.y + 4.5 * scale, w: 3.5 * scale, h: 4.0 * scale, color: wing)
    }

    private func drawSparks(engine: GameEngine, shake: SIMD2<Float>) {
        for sp in engine.sparks {
            let alpha = Float(max(0.0, 1.0 - sp.age / sp.lifetime))
            let sz = Float(sp.size)
            addRect(
                x: Float(sp.pos.x) + shake.x - sz * 0.5,
                y: Float(sp.pos.y) + shake.y - sz * 0.5,
                w: sz,
                h: sz,
                color: sp.color.scaled(1.25, alpha: alpha)
            )
        }
    }

    private func drawFloatingScores(engine: GameEngine, shake: SIMD2<Float>) {
        for fs in engine.floatingScores {
            let alpha = Float(max(0.0, 1.0 - fs.age / fs.lifetime))
            ArcadeFont.emit(
                fs.text,
                x: Float(fs.pos.x) + shake.x,
                y: Float(fs.pos.y) + shake.y,
                pixelSize: 2.2,
                align: .center,
                color: fs.color.scaled(1.25, alpha: alpha)
            ) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }
    }

    private func drawHUD(engine: GameEngine, palette: ArcadePalette, time: Float) {
        let p1 = palette.hudPrimary.scaled(1.15)
        let p2 = palette.hudAccent.scaled(1.15)

        // Top Row 0 HUD
        ArcadeFont.emit("\(engine.score)", x: 140, y: 6, pixelSize: 2.2, align: .right, color: p1) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        // Reserve life icons
        let reserve = max(0, engine.lives - 1)
        for i in 0..<min(6, reserve) {
            let lx = 170 + Float(i) * 20
            drawPlayerBlaster(pos: SIMD2<Float>(lx, 12), palette: palette, scale: 0.65)
        }

        ArcadeFont.emit("HI \(engine.highScore)", x: 465, y: 6, pixelSize: 2.2, align: .center, color: p2) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        ArcadeFont.emit("W\(engine.wave)", x: 702, y: 6, pixelSize: 2.2, align: .right, color: p1) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        if engine.extraLifeFlashTimer > 0 && Int(time * 8.0) % 2 == 0 {
            ArcadeFont.emit("EXTRA LIFE!", x: 360, y: 52, pixelSize: 2.8, align: .center, color: ColorRGBA.white.scaled(1.3)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        // Bottom status strip (Row 31)
        let padLabel = connectedControllerName.map { "PAD: \($0.uppercased())" } ?? "KB + MOUSE"
        ArcadeFont.emit(padLabel, x: 14, y: 750, pixelSize: 1.5, align: .left, color: ColorRGBA(r: 0.72, g: 0.80, b: 0.92, a: 0.65)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        let rightBadge = (isMuted ? "MUTED | " : "") + displayMode.title.uppercased()
        ArcadeFont.emit(rightBadge, x: 706, y: 750, pixelSize: 1.5, align: .right, color: ColorRGBA(r: 0.72, g: 0.80, b: 0.92, a: 0.65)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
    }

    private func drawTitleOverlay(engine: GameEngine, palette: ArcadePalette, time: Float) {
        addRect(x: 68, y: 95, w: 584, h: 525, color: ColorRGBA(r: 0.01, g: 0.02, b: 0.05, a: 0.78))
        drawBoxBorder(x: 68, y: 95, w: 584, h: 525, thickness: 2.0, color: palette.hudAccent.withAlpha(0.75))

        ArcadeFont.emit("CENTIPEDE", x: 360, y: 122, pixelSize: 7.0, align: .center, color: palette.centipedeHead.scaled(1.25)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        // Score legend row
        ArcadeFont.emit("HEAD 100  BODY 10  FLEA 200", x: 360, y: 186, pixelSize: 1.7, align: .center, color: palette.hudAccent) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("SPIDER 300/600/900   SCORPION 1000", x: 360, y: 208, pixelSize: 1.7, align: .center, color: palette.spiderColor.scaled(1.1)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        ArcadeFont.emit("HIGH SCORES", x: 360, y: 248, pixelSize: 2.6, align: .center, color: palette.scorpionColor.scaled(1.1)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        for (idx, entry) in engine.highScoreStore.entries.enumerated() {
            let rowY = 282 + Float(idx) * 26
            let col = idx == 0 ? palette.hudAccent.scaled(1.15) : ColorRGBA(hex: 0xD8E4FF)
            ArcadeFont.emit("\(idx + 1).", x: 168, y: rowY, pixelSize: 2.1, align: .left, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit(entry.initials, x: 224, y: rowY, pixelSize: 2.1, align: .left, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit("\(entry.score)", x: 472, y: rowY, pixelSize: 2.1, align: .right, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit("W\(entry.wave)", x: 552, y: rowY, pixelSize: 1.9, align: .right, color: palette.hudPrimary) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        if Int(time * 2.4) % 2 == 0 {
            let prompt: String
            switch activeGlyphStyle {
            case .playStation: prompt = "PRESS CROSS (X) TO START"
            case .xbox:        prompt = "PRESS A TO START"
            case .keyboardMouse: prompt = "CLICK OR PRESS SPACE TO START"
            }
            ArcadeFont.emit(prompt, x: 360, y: 526, pixelSize: 2.5, align: .center, color: ColorRGBA.white.scaled(1.2)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        ArcadeFont.emit("BONUS LIFE EVERY 12000 PTS", x: 360, y: 562, pixelSize: 1.7, align: .center, color: palette.hudAccent) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("P PAUSE   G DISPLAY MODE   M MUTE   F FULLSCREEN", x: 360, y: 588, pixelSize: 1.5, align: .center, color: ColorRGBA(hex: 0x99B2D9)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
    }

    private func drawHighScoreEntryOverlay(state: HighScoreEntryState, palette: ArcadePalette, time: Float) {
        addRect(x: 90, y: 185, w: 540, h: 330, color: ColorRGBA(r: 0.01, g: 0.02, b: 0.05, a: 0.90))
        drawBoxBorder(x: 90, y: 185, w: 540, h: 330, thickness: 2.2, color: palette.hudAccent)

        ArcadeFont.emit("NEW HIGH SCORE!", x: 360, y: 215, pixelSize: 3.4, align: .center, color: palette.hudAccent.scaled(1.2)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("SCORE \(state.score)   WAVE \(state.wave)", x: 360, y: 262, pixelSize: 2.2, align: .center, color: palette.hudPrimary) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("ENTER YOUR INITIALS", x: 360, y: 304, pixelSize: 2.1, align: .center, color: ColorRGBA.white) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        let blink = Int(time * 5.0) % 2 == 0
        for slot in 0..<3 {
            let cx = 278 + Float(slot) * 82
            let ch = String(HighScoreEntryState.alphabet[state.letters[slot]])
            let isActive = slot == state.activeSlot
            let col = isActive ? palette.hudAccent.scaled(1.3) : ColorRGBA.white
            if isActive {
                drawBoxBorder(x: cx - 28, y: 344, w: 56, h: 60, thickness: 2.2, color: blink ? palette.scorpionColor : palette.hudAccent)
            }
            ArcadeFont.emit(ch, x: cx, y: 356, pixelSize: 5.2, align: .center, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        let hint: String
        switch activeGlyphStyle {
        case .playStation:   hint = "D-PAD LETTER/SLOT   CROSS NEXT   CIRCLE BACK"
        case .xbox:          hint = "D-PAD LETTER/SLOT   A NEXT   B BACK"
        case .keyboardMouse: hint = "TYPE INITIALS OR ARROWS + RETURN TO SAVE"
        }
        ArcadeFont.emit(hint, x: 360, y: 462, pixelSize: 1.5, align: .center, color: ColorRGBA(hex: 0x99B2D9)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
    }

    private func drawGameOverOverlay(engine: GameEngine, palette: ArcadePalette, time: Float) {
        addRect(x: 80, y: 120, w: 560, h: 460, color: ColorRGBA(r: 0.01, g: 0.02, b: 0.05, a: 0.88))
        drawBoxBorder(x: 80, y: 120, w: 560, h: 460, thickness: 2.2, color: palette.hudPrimary)

        ArcadeFont.emit("GAME OVER", x: 360, y: 150, pixelSize: 4.8, align: .center, color: palette.hudPrimary.scaled(1.2)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("FINAL SCORE \(engine.score)   WAVE \(engine.wave)", x: 360, y: 206, pixelSize: 2.1, align: .center, color: palette.hudAccent) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        ArcadeFont.emit("HIGH SCORES", x: 360, y: 248, pixelSize: 2.2, align: .center, color: palette.scorpionColor) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        for (idx, entry) in engine.highScoreStore.entries.enumerated() {
            let rowY = 280 + Float(idx) * 25
            let col = entry.score == engine.score ? palette.hudAccent.scaled(1.2) : ColorRGBA(hex: 0xD8E4FF)
            ArcadeFont.emit("\(idx + 1).", x: 174, y: rowY, pixelSize: 1.9, align: .left, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit(entry.initials, x: 228, y: rowY, pixelSize: 1.9, align: .left, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit("\(entry.score)", x: 468, y: rowY, pixelSize: 1.9, align: .right, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit("W\(entry.wave)", x: 544, y: rowY, pixelSize: 1.8, align: .right, color: palette.hudPrimary) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        if Int(time * 2.4) % 2 == 0 {
            let prompt: String
            switch activeGlyphStyle {
            case .playStation:   prompt = "PRESS CROSS (X) TO PLAY AGAIN"
            case .xbox:          prompt = "PRESS A TO PLAY AGAIN"
            case .keyboardMouse: prompt = "CLICK OR PRESS SPACE TO PLAY AGAIN"
            }
            ArcadeFont.emit(prompt, x: 360, y: 522, pixelSize: 2.3, align: .center, color: ColorRGBA.white.scaled(1.2)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }
    }

    private func drawPauseOverlay(engine: GameEngine, palette: ArcadePalette) {
        addRect(x: 0, y: 0, w: Float(GridSpec.width), h: Float(GridSpec.height), color: ColorRGBA(r: 0, g: 0, b: 0, a: 0.56))
        addRect(x: 80, y: 195, w: 560, h: 350, color: ColorRGBA(r: 0.02, g: 0.03, b: 0.08, a: 0.94))
        drawBoxBorder(x: 80, y: 195, w: 560, h: 350, thickness: 2.2, color: palette.hudAccent)

        ArcadeFont.emit("PAUSED", x: 360, y: 224, pixelSize: 4.5, align: .center, color: palette.hudAccent.scaled(1.2)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        let lines: [String]
        switch activeGlyphStyle {
        case .playStation:
            lines = [
                "STICKS / D-PAD : MOVE BUG BLASTER",
                "CROSS / R2 / R1 / SQUARE : RAPID FIRE",
                "OPTIONS : RESUME",
                "G : DISPLAY MODE  (\(displayMode.title.uppercased()))",
                "M : MUTE   F : FULLSCREEN"
            ]
        case .xbox:
            lines = [
                "STICKS / D-PAD : MOVE BUG BLASTER",
                "A / RT / RB / X : RAPID FIRE",
                "MENU : RESUME",
                "G : DISPLAY MODE  (\(displayMode.title.uppercased()))",
                "M : MUTE   F : FULLSCREEN"
            ]
        case .keyboardMouse:
            lines = [
                "MOUSE / ARROWS / WASD : MOVE BLASTER",
                "CLICK / SPACE / Z / J : RAPID FIRE",
                "SHIFT : PRECISION AIM",
                "G : DISPLAY MODE  (\(displayMode.title.uppercased()))",
                "P / ESC : RESUME   M : MUTE"
            ]
        }

        for (idx, line) in lines.enumerated() {
            ArcadeFont.emit(line, x: 360, y: 294 + Float(idx) * 34, pixelSize: 1.8, align: .center, color: ColorRGBA(hex: 0xD8E4FF)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        ArcadeFont.emit("WAVE \(engine.wave)   SCORE \(engine.score)", x: 360, y: 496, pixelSize: 2.0, align: .center, color: palette.hudPrimary) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
    }

    // MARK: - Low-Level Geometry

    private func addRect(x: Float, y: Float, w: Float, h: Float, color: ColorRGBA) {
        let c = SIMD4<Float>(color.r, color.g, color.b, color.a)
        let p0 = SIMD2<Float>(x, y)
        let p1 = SIMD2<Float>(x + w, y)
        let p2 = SIMD2<Float>(x + w, y + h)
        let p3 = SIMD2<Float>(x, y + h)
        sceneVertices.append(SceneVertex(pos: p0, color: c))
        sceneVertices.append(SceneVertex(pos: p1, color: c))
        sceneVertices.append(SceneVertex(pos: p2, color: c))
        sceneVertices.append(SceneVertex(pos: p0, color: c))
        sceneVertices.append(SceneVertex(pos: p2, color: c))
        sceneVertices.append(SceneVertex(pos: p3, color: c))
    }

    private func addQuad(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>, _ d: SIMD2<Float>, color: ColorRGBA) {
        let col = SIMD4<Float>(color.r, color.g, color.b, color.a)
        sceneVertices.append(SceneVertex(pos: a, color: col))
        sceneVertices.append(SceneVertex(pos: b, color: col))
        sceneVertices.append(SceneVertex(pos: c, color: col))
        sceneVertices.append(SceneVertex(pos: a, color: col))
        sceneVertices.append(SceneVertex(pos: c, color: col))
        sceneVertices.append(SceneVertex(pos: d, color: col))
    }

    private func addTriangle(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>, color: ColorRGBA) {
        let col = SIMD4<Float>(color.r, color.g, color.b, color.a)
        sceneVertices.append(SceneVertex(pos: a, color: col))
        sceneVertices.append(SceneVertex(pos: b, color: col))
        sceneVertices.append(SceneVertex(pos: c, color: col))
    }

    private func addLine(a: SIMD2<Float>, b: SIMD2<Float>, thickness: Float, color: ColorRGBA) {
        let delta = b - a
        let len = simd_length(delta)
        guard len > 0.001 else { return }
        let dir = delta / len
        let normal = SIMD2<Float>(-dir.y, dir.x) * (thickness * 0.5)
        addQuad(a + normal, b + normal, b - normal, a - normal, color: color)
    }

    private func addDisc(center: SIMD2<Float>, radius: Float, segments: Int, color: ColorRGBA) {
        for i in 0..<segments {
            let a0 = (Float(i) / Float(segments)) * 2.0 * .pi
            let a1 = (Float(i + 1) / Float(segments)) * 2.0 * .pi
            let p0 = center + SIMD2<Float>(cosf(a0), sinf(a0)) * radius
            let p1 = center + SIMD2<Float>(cosf(a1), sinf(a1)) * radius
            addTriangle(center, p0, p1, color: color)
        }
    }

    private func drawBoxBorder(x: Float, y: Float, w: Float, h: Float, thickness: Float, color: ColorRGBA) {
        addLine(a: SIMD2<Float>(x, y), b: SIMD2<Float>(x + w, y), thickness: thickness, color: color)
        addLine(a: SIMD2<Float>(x + w, y), b: SIMD2<Float>(x + w, y + h), thickness: thickness, color: color)
        addLine(a: SIMD2<Float>(x + w, y + h), b: SIMD2<Float>(x, y + h), thickness: thickness, color: color)
        addLine(a: SIMD2<Float>(x, y + h), b: SIMD2<Float>(x, y), thickness: thickness, color: color)
    }
}
