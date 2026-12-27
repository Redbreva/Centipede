import AppKit
import BBCController
import BBCFrame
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
    /// The title page's extra pages, on F5, F6 and F7.
    enum Page { case none, scores, controls, scoring }

    let atlas: Atlas
    let renderer: Renderer
    let audio: AudioEngine
    let input: InputManager
    let effects = Effects()
    let engine: GameEngine
    weak var host: GameSceneHost?

    var displayMode: DisplayMode = .modern
    private var isRetro: Bool { displayMode == .micro }
    private var fontDisp: FontStyle { isRetro ? .pixel : .display }
    private var fontBody: FontStyle { isRetro ? .pixel : .body }
    private var fontMono: FontStyle { isRetro ? .pixel : .mono }
    private var hudGlow: Float { isRetro ? 0 : 0.35 }
    private var overlay: Overlay = .none
    private var time = 0.0
    private var accumulator = 0.0
    private let fixedStep = 1.0 / 120.0

    // Camera (world units). The landscape 1128 x 768 field fills the 4:3 picture's width (1024 x ~697 points)
    // between the score line along the top (44 of the picture's 768 points) and a 24-point band along the bottom
    // (lanterns, garden, chain). `cam` is the centre of the field.
    /// Picture points per world unit: the field fits the 1024 x 700 points between the bands.
    private static let fieldScale = min(700 / Float(GridSpec.height), 1024 / Float(GridSpec.width))
    private let viewWorldHeight: Float = 768 / GameScene.fieldScale
    /// How far the picture's centre sits above the field's (the top band is 20 points deeper than the bottom one).
    private let pictureLift: Float = 10 / GameScene.fieldScale
    private let cam = SIMD2<Float>(Float(GridSpec.width / 2), Float(GridSpec.height / 2))
    private var viewPoints = CGSize(width: 1024, height: 768)
    private var pixelHeight: Float = 1536

    private var banner: Banner?
    private var fade: Float = 0
    private var gameOverTime = 0.0
    private var muted = false
    private var lastPhaseName = ""
    /// F8: keyboard only (the default), or the mouse or a joystick as well; kept between runs.
    let controllerSession: BBCControllerSession
    private var controlMode: ControlMode { controllerSession.mode }
    private var musicOn = true
    private let musicVolumeOn: Double
    private var page: Page = .none
    /// The function-key strip's place in the host view (points, y up), the view's size, and the key under the mouse.
    var stripRect: CGRect = .zero
    var hostViewSize: CGSize = .zero
    var stripHover: Int?

    init(renderer: Renderer, audio: AudioEngine, input: InputManager) {
        self.renderer = renderer
        self.atlas = renderer.atlas
        self.audio = audio
        self.input = input
        self.controllerSession = BBCControllerSession(monitor: input.controllerMonitor, allowedModes: [.keys, .mouse, .joystick])
        input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
        musicVolumeOn = audio.musicVolume
        engine = GameEngine()
        renderer.setEmptyField()
        audio.startSong(Song.title, loop: true)
    }

    /// Picture points per world unit.
    private var scale: Float { Float(viewPoints.height) / viewWorldHeight }

    /// Engine space is y-down; the renderer is y-up.
    @inline(__always) private func w(_ p: Vec2) -> SIMD2<Float> { SIMD2(Float(p.x), Float(GridSpec.height - p.y)) }

    private var palette: GardenPalette { engine.currentPalette }
    private var isTitle: Bool { if case .title = engine.phase { return true }; return false }
    private var isEntry: Bool { if case .highScoreEntry = engine.phase { return true }; return false }
    private var isOver: Bool { if case .gameOver = engine.phase { return true }; return false }
    private var isPaused: Bool { overlay == .paused }

    // MARK: Commands

    func startGame() {
        controllerSession.clearPauseBanner()
        input.dropStartKeys()
        engine.startNewGame()
        effects.reset()
        fade = 0
        overlay = .none
        page = .none
        audio.startSong(nil, loop: false)
        banner = Banner(title: "WAVE 1", subtitle: palette.name, time: 0, duration: 2.2, tint: palette.hudAccent.tint)
    }

    private func returnToTitle() {
        controllerSession.clearPauseBanner()
        engine.returnToTitle()
        overlay = .none
        page = .none
        effects.reset()
        audio.shieldOn = false
        audio.tractorOn = false
        audio.alarmOn = false
        audio.startSong(Song.title, loop: true)
        fade = 0
    }

    func pauseIfPlaying() {
        if !isTitle && !isEntry && !isOver, overlay == .none, !engine.isPaused {
            engine.togglePause()
            overlay = .paused
            input.clearAll()
        }
    }

    private func resume() {
        guard overlay == .paused else { return }
        controllerSession.clearPauseBanner()
        if engine.isPaused { engine.togglePause() }
        overlay = .none
    }

    /// Leaves the game for the title page (F11), by way of the initials if the score makes the table.
    private func abandonGame() {
        overlay = .none
        banner = nil
        if !isOver, engine.endGameEarly() {
            effects.reset()
            watchPhase()
        } else {
            returnToTitle()
        }
    }

    func toggleMute() {
        muted.toggle()
        audio.masterMuted = muted
    }

    func toggleMusic() {
        musicOn.toggle()
        audio.musicVolume = musicOn ? musicVolumeOn : 0
    }

    /// F12: Hi-Res or the BBC Micro picture.
    func cycleDisplayMode() {
        displayMode = displayMode == .modern ? .micro : .modern
        UserDefaults.standard.set(displayMode.rawValue, forKey: "displayMode")
    }

    /// The display to start in: Classic the first time the game is run, then the one last chosen.
    func restoreDisplayMode() {
        displayMode = (UserDefaults.standard.object(forKey: "displayMode") as? Int).flatMap(DisplayMode.init(rawValue:)) ?? .micro
    }

    // MARK: Function keys

    /// The twelve keys on the strip, as they stand now.
    func stripKeys() -> [StripKey] {
        let paused = isPaused
        let inGame = !isTitle && !isEntry
        let playing = inGame && !isOver
        let f8Active = (isTitle || paused) && controllerSession.canToggleF8
        let f8State: StripKey.State = f8Active ? (controllerSession.f8IsHighlighted ? .on : .normal) : .dim
        return [
            StripKey(label: "F1", title: isTitle ? "PLAY" : (paused ? "RESUME" : "PLAYING"),
                     state: isTitle || paused ? .normal : (playing ? .on : .dim)),
            StripKey(label: "F2", title: "PAUSE", status: paused ? "ON" : "", state: playing ? (paused ? .on : .normal) : .dim),
            StripKey(label: "F3", title: "SOUND", status: muted ? "OFF" : "ON"),
            StripKey(label: "F4", title: "MUSIC", status: musicOn ? "ON" : "OFF"),
            StripKey(label: "F5", title: "HI-SCORES", state: isTitle ? (page == .scores ? .on : .normal) : .dim),
            StripKey(label: "F6", title: "CONTROLS", state: isTitle ? (page == .controls ? .on : .normal) : .dim),
            StripKey(label: "F7", title: "SCORING", state: isTitle ? (page == .scoring ? .on : .normal) : .dim),
            StripKey(label: "F8", title: "CONTROL", status: controllerSession.mode.title, state: f8State),
            .unused(9),
            StripKey(label: "F10", title: "FULLSCRN"),
            StripKey.endGame(isActiveGame: inGame, state: inGame ? .normal : .dim),
            StripKey(label: "F12", title: "HI-RES", status: isRetro ? "OFF" : "ON", state: isRetro ? .normal : .on),
        ]
    }

    /// A function key pressed, or its button on the strip clicked (1-12).
    func pressKey(_ f: Int) {
        let keys = stripKeys()
        guard (1 ... 12).contains(f), keys[f - 1].state != .dim else { return }
        switch f {
        case 1:
            if isTitle { audio.menuSelect(); startGame() } else if isPaused { resume() }
        case 2: if isPaused { resume() } else { pauseIfPlaying() }
        case 3: toggleMute()
        case 4: toggleMusic()
        case 5: page = page == .scores ? .none : .scores; audio.menuMove()
        case 6: page = page == .controls ? .none : .controls; audio.menuMove()
        case 7: page = page == .scoring ? .none : .scoring; audio.menuMove()
        case 8:
            controllerSession.cycleMode()
            input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
            audio.menuMove()
        case 10: host?.toggleFullscreen()
        case 11: abandonGame()
        case 12: cycleDisplayMode()
        default: break
        }
    }

    // MARK: Update

    func update(dt rawDt: Double, viewPoints: CGSize, pixelHeight: CGFloat) {
        let dt = min(rawDt, 0.1)
        self.viewPoints = viewPoints
        self.pixelHeight = Float(pixelHeight)
        time += dt
        fade = min(1, fade + Float(dt) * 1.6)

        let isActivePlaying = (!isTitle && !isEntry && !isOver && overlay == .none)
        let ctrlTick = controllerSession.tick(
            dt: dt,
            isPlaying: isActivePlaying,
            isPaused: isPaused,
            allowBatteryPopup: !isTitle && !isEntry
        )
        if ctrlTick.shouldAutoPause { pauseIfPlaying() }
        input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
        for (code, f) in KeyStrip.fKeyCodes where input.wasPressed(code) { pressKey(f) }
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
        input.updateFeedback(thrust: 0, fuelFraction: Float(min(1, Double(engine.lives) / 3)), alarm: false, time: time,
                             active: !isTitle && overlay == .none)
        input.endFrame()
    }

    private func updateTitle(_ dt: Double) {
        stepEngine(dt, PlayerInput())
        let m = input.menu()
        // A click counts only with MOUSE chosen on F8.
        if page != .none, m.back || input.mouseClicked { page = .none; audio.menuMove(); return }
        if m.confirm || input.mouseClicked {
            audio.menuSelect()
            startGame()
        }
    }

    private func updatePaused() {
        audio.shieldOn = false
        audio.tractorOn = false
        audio.alarmOn = false
        let m = input.menu()
        // The drop-out screen offers Space for the keys
        if m.pause || m.back || (controllerSession.pauseBanner == .disconnected && m.confirm) { resume() }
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

    /// A point in the picture (points, y up) in renderer space (y up).
    private func pictureToWorld(_ p: CGPoint) -> SIMD2<Double> {
        SIMD2(Double(cam.x) + (Double(p.x) - Double(viewPoints.width) / 2) / Double(scale),
              Double(cam.y + pictureLift) + (Double(p.y) - Double(viewPoints.height) / 2) / Double(scale))
    }

    private func stepEngine(_ dt: Double, _ pi: PlayerInput) {
        accumulator += dt
        var steps = 0
        while accumulator >= fixedStep && steps < 12 {
            if case .playing = engine.phase {
                if let p = pi.pointer {
                    let q = pictureToWorld(p)
                    engine.setPlayerPosition(Vec2(q.x, GridSpec.height - q.y))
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
        let viewH = viewWorldHeight, viewW = viewH * aspect
        var shakeOff = SIMD2<Float>(0, 0)
        let shake = max(effects.shake, Float(engine.screenShake) * 0.5)
        if shake > 0 { shakeOff = SIMD2(effects.r(-1, 1), effects.r(-1, 1)) * shake * 0.6 }
        let c = cam + SIMD2(0, pictureLift) + shakeOff
        frame.worldXform = SIMD4(c.x, c.y, 2 / viewW, 2 / viewH)
        let W = Float(viewPoints.width), H = Float(viewPoints.height)
        frame.hudXform = SIMD4(W / 2, H / 2, 2 / W, 2 / H)
        frame.soft = isTitle && !isRetro
        frame.terrain = isRetro ? nil : backdropUniforms(cam: c, viewW: viewW, viewH: viewH)

        var world = SpriteBatch(atlas: atlas)
        var hud = SpriteBatch(atlas: atlas)
        drawField(into: &world)
        if !isRetro { effects.draw(into: &world) }
        drawFloatingScores(into: &world)

        if isTitle {
            drawTitle(into: &hud, W: W, H: H)
        } else if isEntry {
            drawInitials(into: &hud, W: W, H: H)
        } else {
            drawHUD(into: &hud, W: W, H: H)
            if overlay == .paused { drawPaused(into: &hud, W: W, H: H) }
        }
        if controllerSession.showLowBatteryBanner {
            BBCOverlay.drawLowBatteryBanner(
                percent: controllerSession.lowBatteryToastPercent,
                time: time,
                viewWidth: W,
                viewHeight: H,
                into: &hud
            )
        }
        frame.world = world.items
        frame.hud = hud.items
        if stripRect.width > 0, hostViewSize.width > 0 {
            var strip = SpriteBatch(atlas: atlas)
            KeyStrip.draw(stripKeys(), into: &strip, strip: stripRect, hover: stripHover)
            frame.overlay = strip.items
            let vw = Float(hostViewSize.width), vh = Float(hostViewSize.height)
            frame.overlayXform = SIMD4(vw / 2, vh / 2, 2 / vw, 2 / vh)
        }
        let bloomAmt: Float = isRetro ? 0.0 : 0.18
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
        let arenaW = Float(GridSpec.width)

        // The player zone's dashed top edge on pure black (no frame round the field)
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

    private let black = RGBA(0, 0, 0, 1)
    private let labelBlue = color(0.37, 0.82, 1.0)
    private let gold = color(1, 0.85, 0.45)
    private let grey = color(0.56, 0.64, 0.6)
    private let ink = color(0.88, 0.96, 0.92)

    /// The score line along the top of the picture, as on the BBC: SCORE, HIGH and WAVE, on its own black band.
    private func drawScoreLine(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let style: FontStyle = isRetro ? .mono : .display
        let size = (isRetro ? 19 : 24) * s, track = (isRetro ? 1 : 3) * s
        let y = H - 32 * s
        let value = color(0.97, 0.98, 1.0)
        let score = engine.score
        h.rect(x: 0, y: H - 44 * s, w: W, h: 44 * s, color: black)
        func pair(_ label: String, _ v: String, _ x: Float, _ align: TextAlign, _ lc: RGBA) {
            let lw = h.textWidth(label + "  ", size: size, style: style, tracking: track)
            let total = lw + h.textWidth(v, size: size, style: style, tracking: track)
            let x0 = align == .left ? x : (align == .center ? x - total / 2 : x - total)
            h.text(label, x: x0, y: y, size: size, style: style, color: lc, tracking: track)
            h.text(v, x: x0 + lw, y: y, size: size, style: style, color: value, tracking: track)
        }
        pair("SCORE", String(format: "%07d", score), 32 * s, .left, labelBlue)
        pair("HIGH", String(format: "%07d", max(score, engine.highScore, engine.highScoreStore.topScore)), W / 2, .center, gold)
        pair("WAVE", "\(engine.wave)", W - 32 * s, .right, labelBlue)
    }

    /// The band along the bottom of the picture, under the field.
    private func drawBottomBand(into h: inout SpriteBatch, W: Float, H: Float) {
        h.rect(x: 0, y: 0, w: W, h: 24 * H / 768, color: black)
    }

    private func drawHUD(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let pal = palette
        let rp = retroPalette
        drawScoreLine(into: &h, W: W, H: H)
        drawBottomBand(into: &h, W: W, H: H)

        // Lanterns (lives) along the bottom left.
        for i in 0..<min(engine.lives, 8) {
            let lx = (44 + Float(i) * 30) * s, ly = 12 * s
            if isRetro {
                h.sprite("pixPlayerFill", x: lx, y: ly, w: 20 * s, h: 20 * s, color: rp.playerBody)
                h.sprite("pixPlayerAcc", x: lx, y: ly, w: 20 * s, h: 20 * s, color: rp.playerAcc)
            } else {
                h.sprite("lumen", x: lx, y: ly, w: 24 * s, h: 24 * s, color: pal.playerBody.tint)
                h.sprite("lumenGlow", x: lx, y: ly, w: 24 * s, h: 24 * s, color: glow(color(1, 0.85, 0.45), 1.1))
            }
        }

        // The garden's name in the middle (Hi-Res: the BBC picture keeps its own colours).
        if !isRetro {
            h.text(pal.name.uppercased(), x: W / 2, y: 6 * s, size: 13 * s, style: .body, align: .center, color: pal.podCap.tint,
                   tracking: 2 * s)
        }

        // The chain multiplier along the bottom right while wyrm hits are chaining.
        if engine.combo > 1 {
            let pulse = 0.8 + 0.2 * sinf(Float(time) * 12)
            let hudA = isRetro ? rp.hudAccent : pal.hudAccent.tint
            h.text("CHAIN ×\(engine.combo)", x: W - 32 * s, y: 5 * s, size: 16 * s, style: .mono, align: .right, color: hudA * pulse,
                   tracking: 1 * s)
        }

        if let bn = banner { drawBanner(bn, into: &h, W: W, H: H, s: s) }
        if case .gameOver = engine.phase {
            let hudP = isRetro ? rp.hudPrimary : pal.hudPrimary.tint
            h.glowText("GAME OVER", x: W / 2, y: H / 2, size: (isRetro ? 42 : 58) * s, style: fontDisp, color: hudP,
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

    /// The pause screen: no menu, the keys are on the strip.
    private func drawPaused(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.rect(x: 0, y: 24 * s, w: W, h: H - 68 * s, color: RGBA(0, 0, 0, 0.7))
        h.glowText("PAUSED", x: W / 2, y: H * 0.56, size: 56 * s, style: isRetro ? .mono : .display, color: color(0.85, 1, 0.9),
                   glowStrength: hudGlow, tracking: 10 * s)
        switch controllerSession.pauseBanner {
        case .disconnected:
            h.text("CONTROLLER DISCONNECTED", x: W / 2, y: H * 0.49, size: 18 * s, style: .mono, align: .center, color: color(1.0, 0.38, 0.24))
            h.text("RECONNECT OR PRESS SPACE / F1 FOR KEYS", x: W / 2, y: H * 0.44, size: 14 * s, style: isRetro ? .mono : .body, align: .center, color: color(0.92, 0.97, 0.94))
        case .reconnected:
            h.text("CONTROLLER RECONNECTED", x: W / 2, y: H * 0.49, size: 18 * s, style: .mono, align: .center, color: color(0.45, 0.96, 0.44))
            h.text("F1, F2, ESC OR OPTIONS TO RESUME", x: W / 2, y: H * 0.44, size: 14 * s, style: isRetro ? .mono : .body, align: .center, color: color(0.92, 0.97, 0.94))
        case .none:
            h.text("F2 OR ESC TO CARRY ON", x: W / 2, y: H * 0.46, size: 15 * s, style: isRetro ? .mono : .body,
                   align: .center, color: color(0.84, 0.9, 0.86), tracking: 1.5 * s)
        }
        h.text("F11 TO END GAME (RETURN TO TITLE)", x: W / 2, y: H * 0.39, size: 14 * s, style: .mono, align: .center, color: gold)
        h.text("F8: \(controllerSession.statusText(showNoController: false))", x: W / 2, y: H * 0.34, size: 14 * s, style: .mono, align: .center, color: labelBlue)
    }

    // MARK: Title page

    private func drawTitle(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        // The F5-F7 pages have a solid background of their own, so the garden doesn't show through.
        h.rect(x: 0, y: 24 * s, w: W, h: H - 68 * s, color: page == .none ? RGBA(0, 0, 0, isRetro ? 0.5 : TitleBackdrop.linearFade) : color(0.016, 0.026, 0.02))
        drawScoreLine(into: &h, W: W, H: H)
        drawBottomBand(into: &h, W: W, H: H)
        switch page {
        case .scores: drawScoresPage(into: &h, W: W, H: H); return
        case .controls: drawControlsPage(into: &h, W: W, H: H); return
        case .scoring: drawScoringPage(into: &h, W: W, H: H); return
        case .none: break
        }

        let text: FontStyle = isRetro ? .mono : .body
        let logoW = min(W * 0.62, 620 * s), logoH = logoW * 260 / 1200
        let ly = H * 0.68
        if isRetro {
            let g = BBCTitle.green, m = BBCTitle.magenta
            // The block letters on their own black, so the mushrooms don't show between them.
            TitlePanel.bbcTitle("CENTIPEDE", into: &h, cx: W / 2, cy: ly, width: logoW, maxPixel: 13 * s, scale: s)
            BBCTitle.draw("CENTIPEDE", into: &h, cx: W / 2, cy: ly, width: logoW, maxPixel: 13 * s, rows: [g, g, g, g, m, m, m, m])
        } else {
            h.sprite("dot", x: W / 2, y: ly, w: logoW * 1.4, h: logoH * 1.6, color: glow(color(0.3, 1, 0.5), 0.14))
            h.sprite("logo", x: W / 2, y: ly, w: logoW, h: logoH)
        }
        // Each line of text on its own translucent black, so the mushrooms and the centipede don't run through it.
        let tag = "DEFEND THE NIGHT GARDEN", tagY = ly - (isRetro ? 62 : logoH * 0.62 + 6) * s, tagTracking = (isRetro ? 3 : 6) * s
        TitlePanel.line(into: &h, cx: W / 2, y: tagY, width: h.textWidth(tag, size: 17 * s, style: text, tracking: tagTracking), size: 17 * s, scale: s, style: panel)
        h.text(tag, x: W / 2, y: tagY, size: 17 * s, style: text, align: .center, color: color(0.8, 0.95, 0.85), tracking: tagTracking)

        let blink: Float = Int(time * 2) % 2 == 0 ? 1 : 0.55
        let press = controllerSession.isMouseActive ? "PRESS SPACE, F1 OR CLICK TO PLAY" : "PRESS SPACE OR F1 TO PLAY"
        let pressStyle: FontStyle = isRetro ? .mono : .display
        TitlePanel.line(into: &h, cx: W / 2, y: H * 0.40, width: h.textWidth(press, size: 25 * s, style: pressStyle, tracking: 3 * s), size: 25 * s, scale: s, style: panel)
        h.glowText(press, x: W / 2, y: H * 0.40, size: 25 * s, style: pressStyle, color: gold * blink,
                   glowStrength: isRetro ? 0 : 0.3, tracking: 3 * s)
        let entries = engine.highScoreStore.entries
        let shown = min(entries.count, 3)
        if shown > 0 { TitlePanel.rows(into: &h, cx: W / 2, first: H * 0.31, last: H * 0.31 - Float(shown - 1) * 26 * s, width: 268 * s, scale: s, style: panel) }
        for (i, e) in entries.prefix(3).enumerated() {
            let y = H * 0.31 - Float(i) * 26 * s
            h.text("\(i + 1).", x: W / 2 - 110 * s, y: y, size: 18 * s, style: .mono, color: labelBlue)
            h.text(e.initials, x: W / 2 - 70 * s, y: y, size: 18 * s, style: .mono, color: ink)
            h.text("\(e.score)", x: W / 2 + 110 * s, y: y, size: 18 * s, style: .mono, align: .right, color: ink)
        }
        let hint = "F5 HIGH SCORES   ·   F6 CONTROLS   ·   F7 SCORING"
        TitlePanel.line(into: &h, cx: W / 2, y: H * 0.07, width: h.textWidth(hint, size: 14 * s, style: text, tracking: 1 * s), size: 14 * s, scale: s, style: panel)
        h.text(hint, x: W / 2, y: H * 0.07, size: 14 * s, style: text, align: .center,
               color: grey, tracking: 1 * s)
    }

    /// Behind title text: 70% black in Hi-Res; solid black in the BBC Micro picture, whose field is already
    /// black, so mushrooms stop cleanly at the panel's edge.
    private var panel: TitlePanel.Style { .standard(bbc: isRetro) }

    private func pageHeading(_ title: String, into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.glowText(title, x: W / 2, y: H * 0.80, size: 40 * s, style: .display, color: gold, glowStrength: isRetro ? 0 : 0.4,
                   tracking: 6 * s)
    }

    private func pageFooter(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.text("ESC TO CLOSE   ·   SPACE TO PLAY", x: W / 2, y: H * 0.07, size: 14 * s, style: .body, align: .center,
               color: grey, tracking: 1 * s)
    }

    /// F5: the whole high-score table.
    private func drawScoresPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        pageHeading("HIGH SCORES", into: &h, W: W, H: H)
        let top = H * 0.70
        h.text("NAME", x: W / 2 - 150 * s, y: top, size: 14 * s, style: .body, color: grey, tracking: 2 * s)
        h.text("SCORE", x: W / 2 + 70 * s, y: top, size: 14 * s, style: .body, align: .right, color: grey, tracking: 2 * s)
        h.text("WAVE", x: W / 2 + 190 * s, y: top, size: 14 * s, style: .body, align: .right, color: grey, tracking: 2 * s)
        for (i, e) in engine.highScoreStore.entries.prefix(8).enumerated() {
            let y = top - 44 * s - Float(i) * 40 * s
            h.text("\(i + 1).", x: W / 2 - 200 * s, y: y, size: 22 * s, style: .mono, color: labelBlue)
            h.text(e.initials, x: W / 2 - 150 * s, y: y, size: 22 * s, style: .mono, color: ink)
            h.text("\(e.score)", x: W / 2 + 70 * s, y: y, size: 22 * s, style: .mono, align: .right, color: ink)
            h.text("\(e.wave)", x: W / 2 + 190 * s, y: y, size: 22 * s, style: .mono, align: .right, color: grey)
        }
        pageFooter(into: &h, W: W, H: H)
    }

    /// F6: the keyboard, mouse and controller.
    private func drawControlsPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        pageHeading("CONTROLS", into: &h, W: W, H: H)
        let groups: [(String, [(String, String)])] = [
            ("KEYBOARD", [("Move", "← → ↑ ↓  or  W A S D   (Shift: fine moves)"), ("Fire", "Space  Z  J  Return  Ctrl"),
                          ("Pause", "F2  Esc  P")]),
            ("MOUSE / TRACKPAD", [("Move", "Lumen follows the pointer"), ("Fire", "Click and hold  /  Force Click")]),
            ("CONTROLLER", [("Move", "Left stick or D-pad"), ("Fire", "A / ✕, X / □, the triggers or RB / R1"),
                            ("Pause", "Menu / Options")]),
        ]
        var y = H * 0.70
        for (heading, rows) in groups {
            h.text(heading, x: W / 2, y: y, size: 16 * s, style: .display, align: .center, color: labelBlue, tracking: 3 * s)
            y -= 28 * s
            for r in rows {
                h.text(r.0.uppercased(), x: W / 2 - 20 * s, y: y, size: 14 * s, style: .body, align: .right, color: color(0.62, 0.72, 0.68),
                       tracking: 2 * s)
                h.text(r.1, x: W / 2, y: y, size: 16 * s, style: .body, color: color(0.92, 0.97, 0.94))
                y -= 24 * s
            }
            y -= 18 * s
        }
        h.text("F8 CHOOSES KEYS, MOUSE OR JOYSTICK   ·   NOW: \(controllerSession.statusText(showNoController: true))", x: W / 2, y: H * 0.105, size: 15 * s, style: .body,
               align: .center, color: gold, tracking: 1.5 * s)
        pageFooter(into: &h, W: W, H: H)
    }

    /// F7: what each creature is worth, in the picture's own sprites.
    private func drawScoringPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        pageHeading("SCORING", into: &h, W: W, H: H)
        let pal = palette
        let rp = retroPalette
        typealias Row = (sprite: String, overlay: String?, w: Float, h: Float, tint: RGBA, overTint: RGBA, name: String, points: String)
        let spider = "\(WyrmScoring.stiltmiteFar) - \(WyrmScoring.stiltmiteClose)"
        let rows: [Row] = isRetro ? [
            ("pixHeadFill", "pixHeadAcc0", 30, 30, rp.wyrmHead, rp.wyrmHeadAcc, "Head", "\(WyrmScoring.wyrmHead)"),
            ("pixBodyFill", "pixBodyAcc0", 30, 30, rp.wyrmBody, rp.wyrmBodyAcc, "Body", "\(WyrmScoring.wyrmBody)"),
            ("pixFleaFill0", "pixFleaAcc", 30, 30, rp.fleaBody, rp.fleaAcc, "Flea", "\(WyrmScoring.sporedrop)"),
            ("pixSpiderFill0", "pixSpiderLegs0", 40, 29, rp.spiderBody, rp.spiderLegs, "Spider", spider),
            ("pixScorpionFill0", "pixScorpionAcc", 40, 29, rp.scorpionBody, rp.scorpionAcc, "Scorpion", "\(WyrmScoring.blightmoth)"),
        ] : [
            ("wyrmHead", "wyrmEyes", 36, 36, pal.wyrmHead.tint, glow(pal.wyrmHead.tint, 1.3), "Wyrm head", "\(WyrmScoring.wyrmHead)"),
            ("wyrmBody", "wyrmSpiracles", 34, 34, pal.wyrmBody.tint, glow(pal.wyrmBody.tint, 1.3), "Wyrm body", "\(WyrmScoring.wyrmBody)"),
            ("sporedrop0", nil, 32, 32, pal.sporedropColor.tint, RGBA(1, 1, 1, 1), "Sporedrop", "\(WyrmScoring.sporedrop)"),
            ("stiltmite0", "stiltmiteGlow", 50, 50, pal.stiltmiteColor.tint, glow(pal.stiltmiteColor.tint, 1.3), "Stiltmite", spider),
            ("blightmoth0", "blightmothGlow", 46, 46, pal.blightmothColor.tint, glow(pal.blightmothColor.tint, 1.3), "Blightmoth",
             "\(WyrmScoring.blightmoth)"),
        ]
        for (i, r) in rows.enumerated() {
            let y = H * 0.68 - Float(i) * 56 * s
            h.sprite(r.sprite, x: W / 2 - 170 * s, y: y + 6 * s, w: r.w * s, h: r.h * s, color: r.tint)
            if let o = r.overlay { h.sprite(o, x: W / 2 - 170 * s, y: y + 6 * s, w: r.w * s, h: r.h * s, color: r.overTint) }
            h.text(r.name, x: W / 2 - 110 * s, y: y, size: 20 * s, style: .body, color: color(0.90, 0.97, 0.93))
            h.text(r.points, x: W / 2 + 200 * s, y: y, size: 20 * s, style: .mono, align: .right, color: gold)
        }
        let notes = [
            "The nearer the \(isRetro ? "spider" : "stiltmite") when you hit it, the more it is worth.",
            "Chain wyrm hits for up to ×\(WyrmScoring.maxCombo).   \(isRetro ? "Scorpions" : "Blightmoths") sour the \(isRetro ? "mushrooms" : "pods") they touch.",
            "An extra lantern every \(WyrmScoring.extraLifeInterval.formatted()) points.",
        ]
        for (i, l) in notes.enumerated() {
            h.text(l, x: W / 2, y: H * 0.26 - Float(i) * 26 * s, size: 16 * s, style: .body, align: .center, color: color(0.72, 0.86, 0.78))
        }
        pageFooter(into: &h, W: W, H: H)
    }

    private func drawInitials(into h: inout SpriteBatch, W: Float, H: Float) {
        guard case let .highScoreEntry(state) = engine.phase else { return }
        let s = H / 768
        let k: Float = isRetro ? 0.72 : 1.0
        h.rect(x: 0, y: 24 * s, w: W, h: H - 68 * s, color: RGBA(0, 0, 0, isRetro ? 0.75 : 0.5))
        drawScoreLine(into: &h, W: W, H: H)
        drawBottomBand(into: &h, W: W, H: H)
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
