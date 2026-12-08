import AppKit
import simd
import CentipedeCore

protocol GameSceneHost: AnyObject {
    func toggleFullscreen()
    func quitApp()
}

struct Banner {
    var title: String
    var subtitle: String
    var time: Double
    var duration: Double
    var tint: RGBA
}

extension ColorRGBA {
    /// sRGB palette colour → linear premultiplied sprite tint.
    var tint: RGBA { color(r, g, b) }
    func glowTint(_ k: Float) -> RGBA { glow(color(r, g, b), k) }
}

/// Drives the game engine, effects, audio and HUD, and builds each frame.
final class GameScene {
    enum Overlay { case none, paused }

    let atlas: Atlas
    let renderer: Renderer
    let audio: AudioEngine
    let input: InputManager
    let effects = Effects()
    let engine: GameEngine
    weak var host: GameSceneHost?

    var displayMode: DisplayMode = .modern
    private var isRetro: Bool { displayMode == .micro || displayMode == .crt }
    private var fontDisp: FontStyle { isRetro ? .pixel : .display }
    private var fontBody: FontStyle { isRetro ? .pixel : .body }
    private var fontMono: FontStyle { isRetro ? .pixel : .mono }
    private var hudGlow: Float { displayMode == .micro ? 0 : (displayMode == .crt ? 0.16 : 0.35) }
    private var overlay: Overlay = .none
    private var time = 0.0
    private var accumulator = 0.0
    private let fixedStep = 1.0 / 120.0

    // The field is 720 x 768; it sits centred in an 812-tall world with responsive sidebars that never overlap the arena.
    private let viewWorldHeight: Float = 812
    private let minWorldWidth: Float = 1220
    private let cam = SIMD2<Float>(Float(GridSpec.width / 2), Float(GridSpec.height / 2))
    private var viewPoints = CGSize(width: 1440, height: 900)
    private var pixelHeight: Float = 1800

    private var menuIndex = 0
    private var menuRects: [CGRect] = []
    private var banner: Banner?
    private var fade: Float = 0
    private var gameOverTime = 0.0
    private var lastMouse: CGPoint?
    private var muted = false
    private var lastPhaseName = ""

    init(renderer: Renderer, audio: AudioEngine, input: InputManager) {
        self.renderer = renderer
        self.atlas = renderer.atlas
        self.audio = audio
        self.input = input
        engine = GameEngine()
        renderer.setEmptyField()
        audio.startSong(Song.title, loop: true)
    }

    private var effectiveViewWorldHeight: Float {
        let aspect = Float(max(1, viewPoints.width) / max(1, viewPoints.height))
        return max(viewWorldHeight, minWorldWidth / max(0.2, aspect))
    }

    private var scale: Float { Float(viewPoints.height) / effectiveViewWorldHeight }
    private var arenaRect: CGRect {
        let s = CGFloat(scale)
        let left = viewPoints.width / 2 - CGFloat(GridSpec.width) / 2 * s
        let bottom = viewPoints.height / 2 - CGFloat(cam.y) * s
        return CGRect(x: left, y: bottom, width: CGFloat(GridSpec.width) * s, height: CGFloat(GridSpec.height) * s)
    }

    /// Engine space is y-down; the renderer is y-up.
    @inline(__always) private func w(_ p: Vec2) -> SIMD2<Float> { SIMD2(Float(p.x), Float(GridSpec.height - p.y)) }

    private var palette: GardenPalette { engine.currentPalette }
    private var isTitle: Bool { if case .title = engine.phase { return true }; return false }
    private var isEntry: Bool { if case .highScoreEntry = engine.phase { return true }; return false }

    // MARK: Commands

    func startGame() {
        engine.startNewGame()
        effects.reset()
        fade = 0
        overlay = .none
        audio.startSong(nil, loop: false)
        banner = Banner(title: "WAVE 1", subtitle: palette.name, time: 0, duration: 2.2, tint: palette.hudAccent.tint)
        menuIndex = 0
    }

    private func returnToTitle() {
        engine.returnToTitle()
        overlay = .none
        effects.reset()
        audio.shieldOn = false
        audio.tractorOn = false
        audio.alarmOn = false
        audio.startSong(Song.title, loop: true)
        menuIndex = 0
        fade = 0
    }

    func pauseIfPlaying() {
        if !isTitle && !isEntry, overlay == .none, !engine.isPaused {
            engine.togglePause()
            overlay = .paused
            menuIndex = 0
            input.clearAll()
        }
    }

    func toggleMute() {
        muted.toggle()
        audio.masterMuted = muted
    }

    func cycleDisplayMode() {
        displayMode = DisplayMode(rawValue: (displayMode.rawValue + 1) % DisplayMode.allCases.count) ?? .modern
        banner = Banner(title: displayMode.title, subtitle: "Display mode", time: 0, duration: 1.6, tint: color(0.7, 0.9, 1))
    }

    // MARK: Update

    func update(dt rawDt: Double, viewPoints: CGSize, pixelHeight: CGFloat) {
        let dt = min(rawDt, 0.1)
        self.viewPoints = viewPoints
        self.pixelHeight = Float(pixelHeight)
        time += dt
        fade = min(1, fade + Float(dt) * 1.6)

        if input.wasPressed(InputManager.K.m) && !isEntry { toggleMute() }
        if input.wasPressed(InputManager.K.g) && !isEntry { cycleDisplayMode() }
        if input.wasPressed(InputManager.K.f) && !isEntry { host?.toggleFullscreen() }

        if overlay == .paused {
            updatePaused()
        } else {
            switch engine.phase {
            case .title: updateTitle(dt)
            case .highScoreEntry: updateEntry(dt)
            case .gameOver:
                stepEngine(dt, PlayerInput())
                gameOverTime += dt
                if gameOverTime > 3.5 { gameOverTime = 0; returnToTitle() }
            default: updatePlaying(dt)
            }
        }

        if var b = banner {
            b.time += dt
            banner = b.time < b.duration ? b : nil
        }
        effects.update(dt: Float(dt))
        let lb = palette.lightBarRGB
        input.updateFeedback(thrust: 0, fuelFraction: Float(min(1, Double(engine.lives) / 3)), alarm: false, time: time,
                             active: !isTitle && overlay == .none)
        _ = lb
        input.endFrame()
    }

    private func hoverMenu() {
        if let m = input.mousePoint, m != lastMouse {
            lastMouse = m
            if let i = menuRects.firstIndex(where: { $0.contains(m) }), i != menuIndex {
                menuIndex = i
                audio.menuMove()
            }
        }
    }

    private func titleItems() -> [String] {
        ["LAUNCH", "DISPLAY  \(displayMode.title)", "SOUND  \(muted ? "OFF" : "ON")", "QUIT"]
    }

    private func pauseItems() -> [String] {
        ["RESUME", "DISPLAY  \(displayMode.title)", "SOUND  \(muted ? "OFF" : "ON")", "ABANDON GAME"]
    }

    private func updateTitle(_ dt: Double) {
        stepEngine(dt, PlayerInput())
        hoverMenu()
        let m = input.menu()
        let items = titleItems()
        if m.up { menuIndex = (menuIndex + items.count - 1) % items.count; audio.menuMove() }
        if m.down { menuIndex = (menuIndex + 1) % items.count; audio.menuMove() }
        if m.confirm {
            if input.lastDevice == .mouse, let mp = input.mousePoint, !menuRects.isEmpty, !menuRects.contains(where: { $0.contains(mp) }) {
                audio.menuSelect()
                startGame()
                return
            }
            audio.menuSelect()
            switch menuIndex {
            case 0: startGame()
            case 1: cycleDisplayMode()
            case 2: toggleMute()
            default: host?.quitApp()
            }
        }
    }

    private func updatePaused() {
        audio.shieldOn = false
        audio.tractorOn = false
        audio.alarmOn = false
        hoverMenu()
        let m = input.menu()
        let items = pauseItems()
        if m.pause || m.back { engine.togglePause(); overlay = .none; return }
        if m.up { menuIndex = (menuIndex + items.count - 1) % items.count; audio.menuMove() }
        if m.down { menuIndex = (menuIndex + 1) % items.count; audio.menuMove() }
        if m.confirm {
            audio.menuSelect()
            switch menuIndex {
            case 0: engine.togglePause(); overlay = .none
            case 1: cycleDisplayMode()
            case 2: toggleMute()
            default:
                engine.togglePause()
                returnToTitle()
            }
        }
    }

    private func updateEntry(_ dt: Double) {
        for ch in input.typedCharacters where ch.isLetter || ch.isNumber {
            engine.highScoreTypeChar(ch)
            audio.menuMove()
        }
        if input.wasPressed(InputManager.K.delete) { engine.highScoreBackspace() }
        let m = input.menu()
        if m.up { engine.highScoreMoveChar(delta: 1); audio.menuMove() }
        if m.down { engine.highScoreMoveChar(delta: -1); audio.menuMove() }
        if m.left { engine.highScorePrevSlot() }
        if m.right { engine.highScoreNextSlot() }
        if input.wasPressed(InputManager.K.enter) || input.wasPressed(InputManager.K.keypadEnter) {
            engine.highScoreCommit()
            audio.menuSelect()
        } else if m.confirm && !input.wasPressed(InputManager.K.space) {
            engine.highScoreNextSlot()
            audio.menuSelect()
        }
    }

    private func updatePlaying(_ dt: Double) {
        let m = input.menu()
        if m.pause {
            pauseIfPlaying()
            return
        }
        stepEngine(dt, input.gameplay())
        if engine.isPaused { return }

        audio.shieldOn = engine.hasActiveStiltmite
        audio.tractorOn = engine.hasActiveBlightmoth
        if case .gameOver = engine.phase { gameOverTime = 0 }
    }

    private func stepEngine(_ dt: Double, _ pi: PlayerInput) {
        accumulator += dt
        var steps = 0
        while accumulator >= fixedStep && steps < 12 {
            if case .playing = engine.phase {
                if let p = pi.pointer {
                    let x = Double(cam.x) + (Double(p.x) - Double(viewPoints.width) / 2) / Double(scale)
                    let yUp = Double(cam.y) + (Double(p.y) - Double(viewPoints.height) / 2) / Double(scale)
                    engine.setPlayerPosition(Vec2(x, GridSpec.height - yUp))
                } else if pi.dx != 0 || pi.dy != 0 {
                    let speed = pi.precise ? 130.0 : 330.0
                    engine.movePlayer(delta: Vec2(pi.dx * speed * fixedStep, -pi.dy * speed * fixedStep))
                }
            }
            engine.update(dt: fixedStep, fireHeld: pi.fire)
            harvestSparks()
            accumulator -= fixedStep
            steps += 1
        }
        if steps == 12 { accumulator = 0 }
        handleSounds(engine.drainSoundEvents())
        handleHaptics(engine.drainHapticEvents())
        watchPhase()
    }

    /// The engine emits spark bursts where things break; turn each fresh burst into full effects.
    private func harvestSparks() {
        var bursts: [String: (SIMD2<Float>, ColorRGBA, Int)] = [:]
        for s in engine.sparks where s.age <= fixedStep + 1e-6 {
            let key = "\(Int(s.pos.x / 6)),\(Int(s.pos.y / 6))"
            if var b = bursts[key] { b.2 += 1; bursts[key] = b } else { bursts[key] = (w(s.pos), s.color, 1) }
        }
        for (_, b) in bursts {
            let tint = b.1.tint
            if b.2 >= 30 {
                effects.explosion(at: b.0, size: 1.3, tint: tint, debris: 14, gravity: 0)
                effects.screenFlash = tint * 0.5
            } else if b.2 >= 14 {
                effects.explosion(at: b.0, size: 0.55, tint: tint, debris: 6, gravity: 0)
            } else if b.2 >= 8 {
                effects.explosion(at: b.0, size: 0.35, tint: tint, debris: 3, gravity: 0)
            } else {
                effects.sparks(at: b.0, normal: SIMD2(0, -1), count: 5, tint: tint, speed: 110)
            }
        }
    }

    private func watchPhase() {
        let name: String
        switch engine.phase {
        case .waveTransition: name = "wave"
        case .playerHit: name = "hit"
        case .regeneratingPods: name = "regen"
        case .playing: name = "playing"
        case .highScoreEntry: name = "entry"
        case .gameOver: name = "over"
        case .title: name = "title"
        }
        if name != lastPhaseName {
            if name == "playing" && lastPhaseName == "wave" {
                banner = Banner(title: "WAVE \(engine.wave)", subtitle: palette.name, time: 0, duration: 2.2, tint: palette.hudAccent.tint)
            }
            if name == "regen" {
                banner = Banner(title: "THE GARDEN HEALS", subtitle: "", time: 0, duration: 1.6, tint: palette.podCap.tint)
            }
            if (name == "over" || name == "entry") && lastPhaseName != "entry" {
                audio.startSong(Song.gameOver, loop: false)
                audio.shieldOn = false
                audio.tractorOn = false
            }
            lastPhaseName = name
        }
    }

    private func handleSounds(_ events: [GameSoundEvent]) {
        for e in events {
            switch e {
            case let .thornFire(x): audio.thorn(pan: Double(x))
            case let .podHit(x): audio.podHit(pan: Double(x))
            case let .podDestroyed(x): audio.podBurst(pan: Double(x))
            case let .wyrmHit(isHead, x): audio.wyrmHit(head: isHead, pan: Double(x))
            case let .sporedropHit(x): audio.sporedropHit(pan: Double(x))
            case let .sporedropKilled(x): audio.creatureBurst(big: false, pan: Double(x))
            case let .stiltmiteKilled(points, x):
                audio.creatureBurst(big: true, pan: Double(x))
                audio.bonus(points: points)
            case let .blightmothKilled(x):
                audio.creatureBurst(big: true, pan: Double(x))
                audio.bonus(points: 750)
            case let .playerDeath(x):
                audio.lumenLost(pan: Double(x))
                effects.shake = 12
            case let .podRegen(step): audio.heal(step: step)
            case .extraLife:
                audio.extraLife()
                banner = Banner(title: "EXTRA LANTERN", subtitle: "", time: 0, duration: 2, tint: color(1, 0.9, 0.5))
            case .waveClear:
                audio.waveClear()
                effects.screenFlash = palette.hudAccent.tint * 0.4
            case let .wyrmStep(pitch): audio.wyrmStep(pitch: Double(pitch))
            }
        }
    }

    private func handleHaptics(_ events: [HapticEvent]) {
        for e in events {
            switch e {
            case .shot: input.rumble(intensity: 0.12, sharpness: 0.9)
            case let .kill(heavy): input.rumble(intensity: heavy ? 0.55 : 0.3, sharpness: 0.5, duration: heavy ? 0.1 : 0)
            case .playerDeath: input.rumble(intensity: 1, sharpness: 0.3, duration: 0.6)
            case .extraLife: input.rumble(intensity: 0.5, sharpness: 0.8, duration: 0.15)
            }
        }
    }

    // MARK: Frame building

    func buildFrame(_ frame: FrameData) {
        frame.reset()
        let aspect = Float(viewPoints.width / max(1, viewPoints.height))
        let viewH = effectiveViewWorldHeight, viewW = viewH * aspect
        var shakeOff = SIMD2<Float>(0, 0)
        let shake = max(effects.shake, Float(engine.screenShake) * 0.5)
        if shake > 0 { shakeOff = SIMD2(effects.r(-1, 1), effects.r(-1, 1)) * shake * 0.6 }
        let c = cam + shakeOff
        frame.worldXform = SIMD4(c.x, c.y, 2 / viewW, 2 / viewH)
        let W = Float(viewPoints.width), H = Float(viewPoints.height)
        frame.hudXform = SIMD4(W / 2, H / 2, 2 / W, 2 / H)
        frame.terrain = isRetro ? nil : backdropUniforms(cam: c, viewW: viewW, viewH: viewH)

        var world = SpriteBatch(atlas: atlas)
        var hud = SpriteBatch(atlas: atlas)
        drawField(into: &world)
        if !isRetro { effects.draw(into: &world) }
        drawFloatingScores(into: &world)

        if isTitle {
            drawTitle(into: &hud, W: W, H: H)
        } else if isEntry {
            drawHUD(into: &hud, W: W, H: H)
            drawInitials(into: &hud, W: W, H: H)
        } else {
            drawHUD(into: &hud, W: W, H: H)
            if overlay == .paused { drawMenuPanel(title: "PAUSED", items: pauseItems(), into: &hud, W: W, H: H) }
        }
        if input.lastDevice == .mouse, let m = input.mousePoint, isTitle || overlay == .paused {
            hud.sprite("reticle", x: Float(m.x), y: Float(m.y), w: 20, h: 20, color: glow(color(0.8, 1, 0.85), 0.9))
        }
        frame.world = world.items
        frame.hud = hud.items
        let bloomAmt: Float = displayMode == .modern ? 0.18 : (displayMode == .crt ? 0.35 : 0.0)
        frame.composite.a = SIMD4(Float(displayMode.rawValue), bloomAmt, Float(time), fade)
        frame.composite.flash = effects.screenFlash
    }

    private func backdropUniforms(cam c: SIMD2<Float>, viewW: Float, viewH: Float) -> TerrainUniforms {
        let pal = palette
        var u = TerrainUniforms()
        u.cam = SIMD4(c.x, c.y, viewW, viewH)
        u.params = SIMD4(Float(time), 0, viewH / max(1, pixelHeight), Float(engine.wave) * 1.7)
        let zoneTop = Float(GridSpec.height - Double(GridSpec.playerZoneMinRow) * GridSpec.tileSize)
        let danger: Float = engine.segments.contains { $0.row >= GridSpec.playerZoneMinRow } ? 1 : 0
        u.level = SIMD4(Float(GridSpec.width), Float(GridSpec.height), zoneTop, danger)
        u.rockA = color(0.2, 0.15, 0.1)
        u.rockB = lerp(color(0.1, 0.22, 0.12), pal.podCap.tint, 0.18)
        u.rockC = pal.podCap.tint
        u.edge = pal.hudPrimary.tint
        u.skyTop = color(0.55, 0.65, 0.8)
        u.skyBottom = color(0.03, 0.03, 0.025)
        u.cave = color(0.03, 0.035, 0.03)

        var lights: [(SIMD4<Float>, SIMD4<Float>)] = []
        if !isTitle, case .playing = engine.phase {
            let p = w(engine.playerPos)
            lights.append((SIMD4(p.x, p.y - 6, 170, 1.0 + 0.1 * sinf(Float(time) * 7)), color(1, 0.85, 0.5)))
        }
        for t in engine.thorns { let p = w(t.pos); lights.append((SIMD4(p.x, p.y, 70, 0.7), palette.thornColor.tint)) }
        for s in engine.segments where s.isHead { let p = w(s.pos); lights.append((SIMD4(p.x, p.y, 60, 0.5), pal.wyrmHead.tint)) }
        for l in effects.lights {
            let k = l.life / l.maxLife
            lights.append((SIMD4(l.p.x, l.p.y, l.radius, l.intensity * k * k), l.color))
        }
        for (i, l) in lights.prefix(6).enumerated() { u.setLight(i, pos: l.0, col: l.1) }
        return u
    }

    // MARK: Field drawing

    private struct RetroPalette {
        let mushCap: RGBA
        let mushRim: RGBA
        let poisonCap: RGBA
        let poisonRim: RGBA
        let wyrmHead: RGBA
        let wyrmHeadAcc: RGBA
        let wyrmBody: RGBA
        let wyrmBodyAcc: RGBA
        let playerBody: RGBA
        let playerAcc: RGBA
        let laser: RGBA
        let spiderBody: RGBA
        let spiderLegs: RGBA
        let fleaBody: RGBA
        let fleaAcc: RGBA
        let scorpionBody: RGBA
        let scorpionAcc: RGBA
        let border: RGBA
        let hudPrimary: RGBA
        let hudAccent: RGBA
    }

    private static let retroPalettes: [RetroPalette] = [
        // Wave 1: classic coin-op Centipede (magenta caps, cyan stems/rims, yellow/cyan/orange blaster)
        RetroPalette(
            mushCap: color(1.0, 0.16, 0.80), mushRim: color(0.18, 0.96, 1.0),
            poisonCap: color(0.95, 1.0, 0.16), poisonRim: color(0.15, 1.0, 0.35),
            wyrmHead: color(1.0, 0.14, 0.72), wyrmHeadAcc: color(0.18, 0.96, 1.0),
            wyrmBody: color(1.0, 0.16, 0.78), wyrmBodyAcc: color(0.18, 0.96, 1.0),
            playerBody: color(1.0, 0.88, 0.14), playerAcc: color(0.18, 0.96, 1.0),
            laser: color(0.22, 0.98, 0.76),
            spiderBody: color(1.0, 0.18, 0.80), spiderLegs: color(1.0, 0.86, 0.16),
            fleaBody: color(1.0, 0.92, 0.18), fleaAcc: color(1.0, 0.28, 0.14),
            scorpionBody: color(0.20, 1.0, 0.32), scorpionAcc: color(0.20, 0.95, 1.0),
            border: color(0.18, 0.92, 0.98), hudPrimary: color(0.22, 0.96, 0.76), hudAccent: color(1.0, 0.88, 0.16)
        ),
        // Wave 2: crimson & lime coin-op shift
        RetroPalette(
            mushCap: color(1.0, 0.22, 0.22), mushRim: color(0.22, 1.0, 0.32),
            poisonCap: color(0.25, 0.95, 1.0), poisonRim: color(1.0, 0.25, 0.95),
            wyrmHead: color(1.0, 0.88, 0.15), wyrmHeadAcc: color(1.0, 0.20, 0.20),
            wyrmBody: color(0.22, 1.0, 0.32), wyrmBodyAcc: color(1.0, 0.88, 0.15),
            playerBody: color(1.0, 0.92, 0.22), playerAcc: color(1.0, 0.22, 0.22),
            laser: color(0.22, 1.0, 0.32),
            spiderBody: color(0.22, 0.96, 1.0), spiderLegs: color(1.0, 0.30, 0.22),
            fleaBody: color(1.0, 0.55, 0.15), fleaAcc: color(0.22, 1.0, 0.32),
            scorpionBody: color(1.0, 0.22, 0.90), scorpionAcc: color(1.0, 0.90, 0.20),
            border: color(0.22, 1.0, 0.32), hudPrimary: color(0.22, 1.0, 0.32), hudAccent: color(1.0, 0.88, 0.18)
        ),
        // Wave 3: violet & gold
        RetroPalette(
            mushCap: color(0.75, 0.28, 1.0), mushRim: color(1.0, 0.88, 0.20),
            poisonCap: color(0.20, 1.0, 0.45), poisonRim: color(1.0, 0.25, 0.30),
            wyrmHead: color(0.20, 0.96, 1.0), wyrmHeadAcc: color(1.0, 0.90, 0.20),
            wyrmBody: color(0.80, 0.25, 1.0), wyrmBodyAcc: color(1.0, 0.90, 0.20),
            playerBody: color(1.0, 0.92, 0.20), playerAcc: color(0.75, 0.30, 1.0),
            laser: color(0.20, 0.96, 1.0),
            spiderBody: color(1.0, 0.25, 0.55), spiderLegs: color(0.20, 0.96, 1.0),
            fleaBody: color(0.20, 1.0, 0.55), fleaAcc: color(1.0, 0.88, 0.18),
            scorpionBody: color(1.0, 0.60, 0.18), scorpionAcc: color(0.20, 0.96, 1.0),
            border: color(1.0, 0.88, 0.20), hudPrimary: color(1.0, 0.88, 0.20), hudAccent: color(0.20, 0.96, 1.0)
        ),
        // Wave 4: ice cyan & amber
        RetroPalette(
            mushCap: color(0.18, 0.86, 1.0), mushRim: color(1.0, 0.55, 0.15),
            poisonCap: color(1.0, 0.20, 0.85), poisonRim: color(0.25, 1.0, 0.35),
            wyrmHead: color(1.0, 0.55, 0.15), wyrmHeadAcc: color(1.0, 1.0, 1.0),
            wyrmBody: color(0.18, 0.86, 1.0), wyrmBodyAcc: color(1.0, 0.92, 0.25),
            playerBody: color(1.0, 0.96, 0.90), playerAcc: color(0.18, 0.86, 1.0),
            laser: color(1.0, 0.65, 0.20),
            spiderBody: color(1.0, 0.55, 0.15), spiderLegs: color(0.25, 0.98, 0.95),
            fleaBody: color(1.0, 0.25, 0.55), fleaAcc: color(1.0, 0.92, 0.20),
            scorpionBody: color(0.30, 1.0, 0.40), scorpionAcc: color(1.0, 0.55, 0.15),
            border: color(0.18, 0.86, 1.0), hudPrimary: color(0.18, 0.86, 1.0), hudAccent: color(1.0, 0.65, 0.20)
        ),
    ]

    private var retroPalette: RetroPalette {
        Self.retroPalettes[(max(1, engine.wave) - 1) % Self.retroPalettes.count]
    }

    private func drawField(into b: inout SpriteBatch) {
        if isRetro {
            drawRetroField(into: &b)
            return
        }
        let pal = palette
        let t = Float(time)
        let tile = Float(GridSpec.tileSize)

        // Sculpted 3D Toadstool Mushrooms: cream stem + gill overhang + shaded cap
        for row in 0..<GridSpec.rows {
            for col in 0..<GridSpec.cols {
                guard let pod = engine.grid[row][col] else { continue }
                let p = w(GridSpec.tileCenter(col: col, row: row))
                let hp = max(1, min(4, pod.hp))
                let sway = sinf(t * 1.1 + Float(col) * 0.7 + Float(row)) * 0.018
                let stemTint = pod.isPoisoned ? pal.poisonedStem.tint : pal.podStem.tint
                let capTint = pod.isPoisoned ? pal.poisonedCap.tint : pal.podCap.tint
                b.sprite("mushStem\(hp)", x: p.x, y: p.y, w: tile * 1.24, h: tile * 1.24, rotation: sway, color: stemTint)
                b.sprite(pod.isPoisoned ? "blight\(hp)" : "pod\(hp)", x: p.x, y: p.y, w: tile * 1.24, h: tile * 1.24,
                         rotation: sway, color: capTint)
                b.sprite("podGlow\(hp)", x: p.x, y: p.y, w: tile * 1.24, h: tile * 1.24, rotation: sway,
                         color: capTint * 0.22)
            }
        }

        // The wyrm: legs, then plates, then heads on top
        let segs = engine.segments
        for s in segs {
            let p = w(s.pos)
            let rot = heading(s)
            let frame = abs(Int(s.legPhase * 2)) % 2
            b.sprite("wyrmLegs\(frame)", x: p.x, y: p.y, w: tile * 1.45, h: tile * 1.45, rotation: rot, color: pal.wyrmLegs.tint)
        }
        for s in segs where !s.isHead {
            let p = w(s.pos)
            let rot = heading(s)
            let body = s.isPoisonedPlunge ? lerp(pal.wyrmBody.tint, pal.poisonedCap.tint, 0.5) : pal.wyrmBody.tint
            b.sprite("wyrmBody", x: p.x, y: p.y, w: tile * 1.4, h: tile * 1.4, rotation: rot, color: body)
            b.sprite("wyrmSpiracles", x: p.x, y: p.y, w: tile * 1.4, h: tile * 1.4, rotation: rot,
                     color: pal.hudAccent.glowTint(0.5 + 0.3 * sinf(t * 6 + Float(s.orderInChain))))
        }
        for s in segs where s.isHead {
            let p = w(s.pos)
            let rot = heading(s)
            b.sprite("wyrmHead", x: p.x, y: p.y, w: tile * 1.5, h: tile * 1.5, rotation: rot, color: pal.wyrmHead.tint)
            b.sprite("wyrmEyes", x: p.x, y: p.y, w: tile * 1.5, h: tile * 1.5, rotation: rot, color: pal.hudPrimary.glowTint(2.2))
        }

        if let f = engine.sporedrop {
            let p = w(f.pos)
            let frame = Int(f.wingPhase * 3) % 2
            b.sprite("dot", x: p.x, y: p.y, w: 34, h: 34, color: pal.sporedropColor.glowTint(0.35))
            b.sprite("sporedrop\(frame)", x: p.x, y: p.y, w: 26, h: 26, rotation: sinf(t * 9) * 0.15, color: pal.sporedropColor.tint)
        }
        if let s = engine.stiltmite {
            let p = w(s.pos)
            let frame = Int(s.legPhase * 2) % 2
            b.sprite("stiltmite\(frame)", x: p.x, y: p.y, w: 54, h: 54, color: pal.stiltmiteColor.tint)
            b.sprite("stiltmiteGlow", x: p.x, y: p.y, w: 54, h: 54, color: pal.stiltmiteColor.glowTint(1.6))
        }
        if let m = engine.blightmoth {
            let p = w(m.pos)
            let frame = Int(m.animPhase * 2) % 2
            let rot: Float = m.vx > 0 ? -.pi / 2 : .pi / 2
            b.sprite("blightmoth\(frame)", x: p.x, y: p.y, w: 44, h: 44, rotation: rot, color: pal.blightmothColor.tint)
            b.sprite("blightmothGlow", x: p.x, y: p.y, w: 44, h: 44, rotation: rot, color: pal.poisonedCap.glowTint(1.4))
            if Int(time * 20) % 3 == 0 {
                effects.add(Particle(p: p, v: SIMD2(effects.r(-20, 20), effects.r(-20, 20)), life: 0.8, maxLife: 0.8, size0: 6, size1: 1,
                                     c0: pal.poisonedCap.glowTint(1.5), c1: pal.poisonedCap.glowTint(0), sprite: Effects.S.dot))
            }
        }

        for th in engine.thorns {
            let p = w(th.pos)
            b.segment("bolt", from: p - SIMD2(0, 16), to: p + SIMD2(0, 4), thickness: 5, color: pal.thornColor.glowTint(2.4))
            b.sprite("thorn", x: p.x, y: p.y, w: 5, h: 14, color: pal.thornColor.glowTint(2))
        }

        if !isTitle, case .playing = engine.phase {
            let p = w(engine.playerPos)
            let bob = sinf(t * 4) * 1.2
            b.sprite("dot", x: p.x, y: p.y - 4, w: 46, h: 46, color: glow(color(1, 0.85, 0.5), 0.22))
            b.sprite("lumen", x: p.x, y: p.y + bob, w: 34, h: 34, color: pal.playerBody.tint)
            b.sprite("lumenGlow", x: p.x, y: p.y + bob, w: 34, h: 34, color: glow(color(1, 0.85, 0.45), 1.4))
        }
    }

    private func drawRetroField(into b: inout SpriteBatch) {
        let rp = retroPalette
        let tile = Float(GridSpec.tileSize)
        let arenaW = Float(GridSpec.width), arenaH = Float(GridSpec.height)

        // Crisp 8-bit playfield frame on pure black
        b.rect(x: -2, y: 0, w: 2, h: arenaH, color: rp.border)
        b.rect(x: arenaW, y: 0, w: 2, h: arenaH, color: rp.border)
        b.rect(x: -2, y: -2, w: arenaW + 4, h: 2, color: rp.border)
        b.rect(x: -2, y: arenaH, w: arenaW + 4, h: 2, color: rp.border)
        let zoneTop = Float(GridSpec.height - Double(GridSpec.playerZoneMinRow) * GridSpec.tileSize)
        for dx in stride(from: Float(6), to: arenaW - 6, by: 24) {
            b.rect(x: dx, y: zoneTop, w: 8, h: 1.5, color: rp.border * 0.35)
        }

        // Crisp 8-bit mushrooms (4 damage stages, outlined dome + rectangular stem)
        for row in 0..<GridSpec.rows {
            for col in 0..<GridSpec.cols {
                guard let pod = engine.grid[row][col] else { continue }
                let p = w(GridSpec.tileCenter(col: col, row: row))
                let hp = max(1, min(4, pod.hp))
                let capCol = pod.isPoisoned ? rp.poisonCap : rp.mushCap
                let rimCol = pod.isPoisoned ? rp.poisonRim : rp.mushRim
                b.sprite("pixMushCap\(hp)", x: p.x, y: p.y, w: tile * 1.02, h: tile * 1.02, color: capCol)
                b.sprite("pixMushRim\(hp)", x: p.x, y: p.y, w: tile * 1.02, h: tile * 1.02, color: rimCol)
            }
        }

        // 8-bit Centipede segments
        for s in engine.segments {
            let p = w(s.pos)
            let rot = heading(s)
            let frame = abs(Int(s.legPhase * 2)) % 2
            if s.isHead {
                b.sprite("pixHeadFill", x: p.x, y: p.y, w: tile * 1.08, h: tile * 1.08, rotation: rot, color: rp.wyrmHead)
                b.sprite("pixHeadAcc\(frame)", x: p.x, y: p.y, w: tile * 1.08, h: tile * 1.08, rotation: rot, color: rp.wyrmHeadAcc)
            } else {
                let bodyCol = s.isPoisonedPlunge ? rp.poisonCap : rp.wyrmBody
                b.sprite("pixBodyFill", x: p.x, y: p.y, w: tile * 1.05, h: tile * 1.05, rotation: rot, color: bodyCol)
                b.sprite("pixBodyAcc\(frame)", x: p.x, y: p.y, w: tile * 1.05, h: tile * 1.05, rotation: rot, color: rp.wyrmBodyAcc)
            }
        }

        // Flea, Spider, Scorpion
        if let f = engine.sporedrop {
            let p = w(f.pos)
            let frame = Int(f.wingPhase * 3) % 2
            b.sprite("pixFleaFill\(frame)", x: p.x, y: p.y, w: tile * 1.08, h: tile * 1.08, color: rp.fleaBody)
            b.sprite("pixFleaAcc", x: p.x, y: p.y, w: tile * 1.08, h: tile * 1.08, color: rp.fleaAcc)
        }
        if let s = engine.stiltmite {
            let p = w(s.pos)
            let frame = Int(s.legPhase * 2) % 2
            b.sprite("pixSpiderFill\(frame)", x: p.x, y: p.y, w: tile * 1.55, h: tile * 1.12, color: rp.spiderBody)
            b.sprite("pixSpiderLegs\(frame)", x: p.x, y: p.y, w: tile * 1.55, h: tile * 1.12, color: rp.spiderLegs)
        }
        if let m = engine.blightmoth {
            let p = w(m.pos)
            let frame = Int(m.animPhase * 2) % 2
            let flip: Float = m.vx > 0 ? -1 : 1
            b.sprite("pixScorpionFill\(frame)", x: p.x, y: p.y, w: tile * 1.55 * flip, h: tile * 1.12, color: rp.scorpionBody)
            b.sprite("pixScorpionAcc", x: p.x, y: p.y, w: tile * 1.55 * flip, h: tile * 1.12, color: rp.scorpionAcc)
        }

        // Crisp 8-bit laser bolts
        for th in engine.thorns {
            let p = w(th.pos)
            b.sprite("pixLaser", x: p.x, y: p.y, w: 4, h: 14, color: rp.laser)
        }

        // Player teardrop blaster
        if !isTitle, case .playing = engine.phase {
            let p = w(engine.playerPos)
            b.sprite("pixPlayerFill", x: p.x, y: p.y, w: tile * 1.22, h: tile * 1.22, color: rp.playerBody)
            b.sprite("pixPlayerAcc", x: p.x, y: p.y, w: tile * 1.22, h: tile * 1.22, color: rp.playerAcc)
        }
    }

    /// Facing angle of a segment in renderer space (sprites are drawn facing +x).
    private func heading(_ s: WyrmSegment) -> Float {
        let dx = Float(s.targetCol - s.col), dy = Float(-(s.targetRow - s.row))
        if dx == 0 && dy == 0 { return s.dirX > 0 ? 0 : .pi }
        let a = atan2f(dy, dx)
        // Blend toward the horizontal direction while stepping down so the turn reads as a curve.
        if dx == 0 {
            let side: Float = s.dirX > 0 ? 0 : .pi
            let mp = Float(s.moveProgress)
            return side + (a - side) * sinf(mp * .pi)
        }
        return a
    }

    private func drawFloatingScores(into b: inout SpriteBatch) {
        for f in engine.floatingScores {
            let p = w(f.pos)
            let a = Float(max(0, 1 - f.age / f.lifetime))
            b.text(f.text, x: p.x, y: p.y + 10, size: isRetro ? 11 : 14, style: fontDisp, align: .center, color: f.color.tint * a)
        }
    }

    // MARK: HUD

    private func drawHUD(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.55, min(1.6, H / effectiveViewWorldHeight))
        let a = arenaRect
        let sideW = max(1, Float(a.minX))
        let sideS = max(0.40, min(s, (sideW - 14) / 225))
        let leftX = Float(a.minX) / 2, rightX = (Float(a.maxX) + W) / 2
        let pal = palette
        let rp = retroPalette
        let hudP = isRetro ? rp.hudPrimary : pal.hudPrimary.tint
        let hudA = isRetro ? rp.hudAccent : pal.hudAccent.tint
        let label = isRetro ? rp.border * 0.85 : color(0.62, 0.7, 0.66)
        let bright = isRetro ? rp.hudPrimary : color(0.95, 0.97, 0.92)
        let k: Float = isRetro ? 0.72 : 1.0

        h.text("SCORE", x: leftX, y: H - 80 * sideS, size: 15 * sideS * k, style: fontBody, align: .center, color: label, tracking: 2 * sideS)
        h.glowText(String(format: "%07d", engine.score), x: leftX, y: H - 118 * sideS, size: 28 * sideS * k, style: fontMono, color: bright,
                   glowStrength: hudGlow, tracking: isRetro ? 2 * sideS : 0)
        h.text("HIGH SCORE", x: leftX, y: H - 178 * sideS, size: 15 * sideS * k, style: fontBody, align: .center, color: hudP, tracking: 2 * sideS)
        h.glowText(String(format: "%07d", engine.highScore), x: leftX, y: H - 214 * sideS, size: 24 * sideS * k, style: fontMono,
                   color: isRetro ? rp.hudAccent : bright * 0.85, glowStrength: hudGlow * 0.7, tracking: isRetro ? 2 * sideS : 0)
        if engine.combo > 1 {
            let pulse = 0.8 + 0.2 * sinf(Float(time) * 12)
            h.text("CHAIN", x: leftX, y: H - 290 * sideS, size: 14 * sideS * k, style: fontBody, align: .center, color: label, tracking: 2 * sideS)
            h.glowText("×\(engine.combo)", x: leftX, y: H - 350 * sideS, size: 52 * sideS * k, style: fontDisp, color: hudA * pulse,
                       glowStrength: hudGlow * 1.4)
        }

        h.text("WAVE", x: rightX, y: H - 80 * sideS, size: 15 * sideS * k, style: fontBody, align: .center, color: label, tracking: 2 * sideS)
        h.glowText("\(engine.wave)", x: rightX, y: H - 126 * sideS, size: 42 * sideS * k, style: fontDisp, color: hudA, glowStrength: hudGlow)
        if !isRetro {
            h.text(pal.name.uppercased(), x: rightX, y: H - 156 * sideS, size: 13 * sideS, style: .body, align: .center, color: pal.podCap.tint,
                   tracking: 2 * sideS)
        }
        h.text(isRetro ? "LIVES" : "LANTERNS", x: rightX, y: H - 214 * sideS, size: 15 * sideS * k, style: fontBody, align: .center, color: label,
               tracking: 2 * sideS)
        let n = min(engine.lives, 6)
        for i in 0..<n {
            let lx = rightX + (Float(i) - Float(n - 1) / 2) * 30 * sideS
            let ly = H - 246 * sideS
            if isRetro {
                h.sprite("pixPlayerFill", x: lx, y: ly, w: 22 * sideS, h: 22 * sideS, color: rp.playerBody)
                h.sprite("pixPlayerAcc", x: lx, y: ly, w: 22 * sideS, h: 22 * sideS, color: rp.playerAcc)
            } else {
                h.sprite("lumen", x: lx, y: ly, w: 28 * sideS, h: 28 * sideS, color: pal.playerBody.tint)
                h.sprite("lumenGlow", x: lx, y: ly, w: 28 * sideS, h: 28 * sideS, color: glow(color(1, 0.85, 0.45), 1.1))
            }
        }

        if let bn = banner { drawBanner(bn, into: &h, W: W, H: H, s: s) }
        if case .gameOver = engine.phase {
            h.glowText("GAME OVER", x: W / 2, y: H / 2, size: min(58 * s * k, Float(a.width) * 0.13), style: fontDisp, color: hudP,
                       glowStrength: hudGlow * 1.6, tracking: 6 * s)
        }
    }

    private func drawBanner(_ bn: Banner, into h: inout SpriteBatch, W: Float, H: Float, s: Float) {
        let inT = Float(min(1, bn.time * 4)), outT = Float(min(1, (bn.duration - bn.time) * 3))
        let a = min(inT, outT)
        let y = H * 0.55
        let k: Float = isRetro ? 0.72 : 1.0
        h.glowText(bn.title, x: W / 2, y: y, size: 36 * s * k, style: fontDisp, color: bn.tint * a, glowStrength: hudGlow, tracking: 4 * s)
        if !bn.subtitle.isEmpty {
            h.text(bn.subtitle, x: W / 2, y: y - 38 * s, size: 18 * s * k, style: fontBody, align: .center, color: color(0.85, 0.92, 0.88) * a,
                   tracking: 2 * s)
        }
    }

    // MARK: Menus

    private func drawMenuPanel(title: String, items: [String], into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.55, min(1.6, H / effectiveViewWorldHeight))
        let k: Float = isRetro ? 0.72 : 1.0
        h.rect(x: 0, y: 0, w: W, h: H, color: RGBA(0, 0, 0, isRetro ? 0.78 : 0.55))
        h.glowText(title, x: W / 2, y: H * 0.62, size: 54 * s * k, style: fontDisp,
                   color: isRetro ? retroPalette.hudAccent : color(0.85, 1, 0.9), glowStrength: hudGlow, tracking: 8 * s)
        drawMenuItems(items, into: &h, W: W, topY: H * 0.5, s: s)
    }

    private func drawMenuItems(_ items: [String], into h: inout SpriteBatch, W: Float, topY: Float, s: Float) {
        menuRects = []
        let k: Float = isRetro ? 0.72 : 1.0
        let fSize = 23 * s * k
        let trk = isRetro ? 2 * s : 3 * s
        for (i, item) in items.enumerated() {
            let y = topY - Float(i) * 42 * s
            let sel = i == menuIndex
            let tw = h.textWidth(item, size: fSize, style: fontDisp, tracking: trk)
            menuRects.append(CGRect(x: CGFloat(W / 2 - tw / 2 - 30 * s), y: CGFloat(y - 12 * s), width: CGFloat(tw + 60 * s),
                                    height: CGFloat(38 * s)))
            if sel {
                let pulse = 0.75 + 0.25 * sinf(Float(time) * 6)
                if !isRetro {
                    h.segment("vignetteBar", from: SIMD2(W / 2 - tw / 2 - 60 * s, y + 9 * s), to: SIMD2(W / 2 + tw / 2 + 60 * s, y + 9 * s),
                              thickness: 32 * s, color: glow(color(0.3, 0.9, 0.5), 0.35 * pulse))
                }
                h.text("›", x: W / 2 - tw / 2 - 24 * s, y: y, size: fSize, style: fontDisp, align: .center,
                       color: isRetro ? retroPalette.hudAccent : color(0.6, 1, 0.75))
            }
            h.text(item, x: W / 2, y: y, size: fSize, style: fontDisp, align: .center,
                   color: sel ? (isRetro ? retroPalette.hudAccent : color(1, 1, 1)) : color(0.6, 0.68, 0.64), tracking: trk)
        }
    }

    private func drawTitle(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.55, min(1.6, H / effectiveViewWorldHeight))
        let a = arenaRect
        let sideW = max(1, Float(a.minX))
        let sideS = max(0.40, min(s, (sideW - 14) / 255))
        let menuS = min(s, Float(a.width) / 680)
        let rp = retroPalette
        h.rect(x: Float(a.minX), y: Float(a.minY), w: Float(a.width), h: Float(a.height), color: RGBA(0, 0, 0, isRetro ? 0.5 : 0.35))
        let logoW = min(Float(a.width) * 0.90, 740 * s), logoH = logoW * 260 / 1200
        let ly = H * 0.8
        if isRetro {
            h.glowText("CENTIPEDE", x: W / 2, y: ly - 16 * menuS, size: min(54 * menuS, Float(a.width) * 0.085), style: .pixel,
                       color: rp.mushCap, glowStrength: hudGlow, tracking: 4 * menuS)
        } else {
            h.sprite("dot", x: W / 2, y: ly, w: logoW * 1.4, h: logoH * 1.6, color: glow(color(0.3, 1, 0.5), 0.14))
            h.sprite("logo", x: W / 2, y: ly, w: logoW, h: logoH)
        }
        h.text("DEFEND THE NIGHT GARDEN", x: W / 2, y: ly - logoH * 0.62, size: isRetro ? 12 * menuS : 17 * menuS, style: fontBody,
               align: .center, color: isRetro ? rp.hudPrimary : color(0.8, 0.95, 0.85), tracking: isRetro ? 3 * menuS : 6 * menuS)
        drawMenuItems(titleItems(), into: &h, W: W, topY: H * 0.5, s: menuS)

        let leftX = Float(a.minX) / 2, rightX = (Float(a.maxX) + W) / 2
        let pal = palette
        let k: Float = isRetro ? 0.72 : 1.0
        h.text(isRetro ? "CAST" : "THE BLIGHT", x: leftX, y: H * 0.72, size: 17 * sideS * k, style: fontDisp, align: .center,
               color: isRetro ? rp.hudAccent : color(1, 0.8, 0.4), tracking: 3 * sideS)
        if isRetro {
            let retroRows: [(String, String, Float, Float, RGBA, RGBA, String)] = [
                ("pixHeadFill", "pixHeadAcc0", 24, 24, rp.wyrmHead, rp.wyrmHeadAcc, "Head  \(WyrmScoring.wyrmHead)"),
                ("pixBodyFill", "pixBodyAcc0", 24, 24, rp.wyrmBody, rp.wyrmBodyAcc, "Body  \(WyrmScoring.wyrmBody)"),
                ("pixFleaFill0", "pixFleaAcc", 24, 24, rp.fleaBody, rp.fleaAcc, "Flea  \(WyrmScoring.sporedrop)"),
                ("pixSpiderFill0", "pixSpiderLegs0", 30, 22, rp.spiderBody, rp.spiderLegs, "Spider  \(WyrmScoring.stiltmiteFar)–\(WyrmScoring.stiltmiteClose)"),
                ("pixScorpionFill0", "pixScorpionAcc", 30, 22, rp.scorpionBody, rp.scorpionAcc, "Scorpion  \(WyrmScoring.blightmoth)")
            ]
            for (i, r) in retroRows.enumerated() {
                let y = H * 0.72 - 54 * sideS - Float(i) * 52 * sideS
                h.sprite(r.0, x: leftX - 96 * sideS, y: y + 4 * sideS, w: r.2 * sideS, h: r.3 * sideS, color: r.4)
                h.sprite(r.1, x: leftX - 96 * sideS, y: y + 4 * sideS, w: r.2 * sideS, h: r.3 * sideS, color: r.5)
                h.text(r.6, x: leftX - 66 * sideS, y: y, size: 11 * sideS, style: .pixel, color: rp.hudPrimary)
            }
        } else {
            let rows: [(String, String?, Float, RGBA, String)] = [
                ("wyrmHead", "wyrmEyes", 30, pal.wyrmHead.tint, "Wyrm head   \(WyrmScoring.wyrmHead)"),
                ("wyrmBody", "wyrmSpiracles", 28, pal.wyrmBody.tint, "Wyrm body   \(WyrmScoring.wyrmBody)"),
                ("sporedrop0", nil, 28, pal.sporedropColor.tint, "Sporedrop   \(WyrmScoring.sporedrop)"),
                ("stiltmite0", "stiltmiteGlow", 44, pal.stiltmiteColor.tint,
                 "Stiltmite   \(WyrmScoring.stiltmiteFar)–\(WyrmScoring.stiltmiteClose)"),
                ("blightmoth0", "blightmothGlow", 40, pal.blightmothColor.tint, "Blightmoth   \(WyrmScoring.blightmoth)")
            ]
            for (i, r) in rows.enumerated() {
                let y = H * 0.72 - 54 * sideS - Float(i) * 52 * sideS
                h.sprite(r.0, x: leftX - 90 * sideS, y: y + 6 * sideS, w: r.2 * sideS, h: r.2 * sideS, color: r.3)
                if let g = r.1 { h.sprite(g, x: leftX - 90 * sideS, y: y + 6 * sideS, w: r.2 * sideS, h: r.2 * sideS, color: glow(r.3, 1.3)) }
                h.text(r.4, x: leftX - 60 * sideS, y: y, size: 16 * sideS, style: .body, color: color(0.88, 0.94, 0.9))
            }
        }
        h.text("Chain wyrm hits for up to ×\(WyrmScoring.maxCombo).", x: leftX, y: H * 0.72 - 330 * sideS, size: isRetro ? 8.5 * sideS : 13 * sideS,
               style: fontBody, align: .center, color: color(0.7, 0.8, 0.74))
        h.text("Blightmoths sour the pods they touch.", x: leftX, y: H * 0.72 - 350 * sideS, size: isRetro ? 8.5 * sideS : 13 * sideS,
               style: fontBody, align: .center, color: color(0.7, 0.8, 0.74))

        if Int(time / 8) % 2 == 1 {
            h.text("TOP KEEPERS", x: rightX, y: H * 0.72, size: 17 * sideS * k, style: fontDisp, align: .center,
                   color: isRetro ? rp.hudAccent : color(1, 0.8, 0.4), tracking: 3 * sideS)
            for (i, e) in engine.highScoreStore.entries.prefix(8).enumerated() {
                let y = H * 0.72 - 34 * sideS - Float(i) * 26 * sideS
                h.text("\(i + 1). \(e.initials)", x: rightX - 100 * sideS, y: y, size: 16 * sideS * k, style: fontMono, color: color(0.85, 0.92, 0.88))
                h.text("\(e.score)", x: rightX + 100 * sideS, y: y, size: 16 * sideS * k, style: fontMono, align: .right, color: color(0.85, 0.92, 0.88))
            }
        } else {
            drawControls(into: &h, x: rightX, y: H * 0.72, s: sideS)
        }
        h.text("M mute   G display   F full screen   Esc pause", x: W / 2, y: 22 * s, size: isRetro ? 9.5 * s : 13 * s,
               style: fontBody, align: .center, color: color(0.5, 0.58, 0.54), tracking: 1 * s)
    }

    private func drawControls(into h: inout SpriteBatch, x: Float, y: Float, s: Float) {
        let rows: [(String, String)]
        let heading: String
        switch input.lastDevice {
        case .playstation: heading = "DUALSENSE"; rows = [("Move", "Left stick / D-pad"), ("Fire", "✕  □  R2  R1  L2"), ("Pause", "Options")]
        case .xbox: heading = "XBOX"; rows = [("Move", "Left stick / D-pad"), ("Fire", "A  X  RT  RB  LT"), ("Pause", "Menu")]
        case .gamepad: heading = "CONTROLLER"; rows = [("Move", "Left stick"), ("Fire", "A or right trigger"), ("Pause", "Menu")]
        case .mouse: heading = "MOUSE / TRACKPAD"; rows = [("Move", "Lumen follows the pointer"), ("Fire", "Click and hold"), ("Pause", "Esc")]
        case .keyboard: heading = "KEYBOARD"; rows = [("Move", "Arrows or WASD  (Shift: fine)"), ("Fire", "Space / Z / Return"), ("Pause", "Esc / P")]
        }
        let k: Float = isRetro ? 0.72 : 1.0
        h.text(heading, x: x, y: y, size: 17 * s * k, style: fontDisp, align: .center,
               color: isRetro ? retroPalette.hudAccent : color(0.5, 1, 0.7), tracking: 3 * s)
        for (i, r) in rows.enumerated() {
            let yy = y - 34 * s - Float(i) * 46 * s
            h.text(r.0.uppercased(), x: x, y: yy, size: 13 * s * k, style: fontBody, align: .center, color: color(0.62, 0.7, 0.66), tracking: 2 * s)
            h.text(r.1, x: x, y: yy - 20 * s, size: isRetro ? 9.5 * s : 16 * s, style: fontBody, align: .center, color: color(0.92, 0.97, 0.94))
        }
    }

    private func drawInitials(into h: inout SpriteBatch, W: Float, H: Float) {
        guard case let .highScoreEntry(state) = engine.phase else { return }
        let s = max(0.55, min(1.6, H / effectiveViewWorldHeight))
        let k: Float = isRetro ? 0.72 : 1.0
        h.rect(x: 0, y: 0, w: W, h: H, color: RGBA(0, 0, 0, isRetro ? 0.75 : 0.5))
        h.glowText("NEW HIGH SCORE", x: W / 2, y: H * 0.68, size: 48 * s * k, style: fontDisp, color: color(1, 0.85, 0.4),
                   glowStrength: hudGlow * 1.4, tracking: 6 * s)
        h.text("\(state.score)", x: W / 2, y: H * 0.6, size: 32 * s * k, style: fontMono, align: .center, color: color(1, 1, 1))
        let letters = Array(state.initialsString)
        for i in 0..<3 {
            let x = W / 2 + Float(i - 1) * 80 * s
            let sel = i == state.activeSlot
            let pulse: Float = sel ? 0.7 + 0.3 * sinf(Float(time) * 8) : 0.4
            h.rect(x: x - 30 * s, y: H * 0.42 - 14 * s, w: 60 * s, h: 4 * s,
                   color: isRetro ? color(0.2, 0.95, 0.8) * pulse : glow(color(0.4, 1, 0.6), 1.5 * pulse))
            h.glowText(String(letters[i]), x: x, y: H * 0.42, size: 58 * s * k, style: fontDisp,
                       color: sel ? color(1, 1, 1) : color(0.7, 0.8, 0.75), glowStrength: sel ? hudGlow : 0)
        }
        h.text("Type your initials, or use ↑ ↓ ← →.  Return to save.", x: W / 2, y: H * 0.3, size: 16 * s * k, style: fontBody,
               align: .center, color: color(0.75, 0.88, 0.8))
    }

    // MARK: Screenshot harness hooks

    func debugPump(input pi: PlayerInput, seconds: Double) {
        var t = 0.0
        while t < seconds {
            stepEngine(fixedStep, pi)
            effects.update(dt: Float(fixedStep))
            time += fixedStep
            t += fixedStep
        }
        fade = 1
    }

    func debugSetView(_ size: CGSize, pixelHeight: CGFloat) {
        viewPoints = size
        self.pixelHeight = Float(pixelHeight)
    }

    func debugAdvanceTitle(_ seconds: Double) {
        var t = 0.0
        while t < seconds { update(dt: 1.0 / 60, viewPoints: viewPoints, pixelHeight: CGFloat(pixelHeight)); t += 1.0 / 60 }
    }

    func debugPause() { pauseIfPlaying() }
}
