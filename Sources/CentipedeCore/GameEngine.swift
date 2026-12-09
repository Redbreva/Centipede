import Foundation

public enum WyrmScoring {
    public static let podDestroyed = 2
    public static let podRegen = 10
    public static let wyrmBody = 20
    public static let wyrmHead = 150
    public static let sporedrop = 250
    public static let stiltmiteFar = 250
    public static let stiltmiteMedium = 500
    public static let stiltmiteClose = 750
    public static let blightmoth = 800
    public static let extraLifeInterval = 15_000
    public static let maxReserveLives = 6
    /// Wyrm hits landed within this many seconds of each other build a chain multiplier.
    public static let comboWindow = 0.9
    public static let maxCombo = 4
}

public final class GameEngine {
    public private(set) var phase: GamePhase = .title
    public private(set) var wave: Int = 1
    public private(set) var score: Int = 0
    public private(set) var highScore: Int = 0
    public private(set) var lives: Int = 3 // Reserve lives after current life (3 total initially -> 2 reserve + active, or 3 displayed)
    public private(set) var nextExtraLifeScore: Int = WyrmScoring.extraLifeInterval

    public private(set) var grid: [[Pod?]]
    public private(set) var playerPos: Vec2 = GridSpec.tileCenter(col: GridSpec.centerCol, row: 29)
    public private(set) var thorns: [Thorn] = []
    public private(set) var segments: [WyrmSegment] = []
    public private(set) var sporedrop: Sporedrop?
    public private(set) var stiltmite: Stiltmite?
    public private(set) var blightmoth: Blightmoth?
    public private(set) var floatingScores: [FloatingScore] = []
    public private(set) var sparks: [SparkParticle] = []

    public private(set) var screenShake: Double = 0
    /// Current chain multiplier (1...4) for consecutive wyrm hits.
    public private(set) var combo: Int = 1
    private var comboTimer: Double = 0
    public private(set) var extraLifeFlashTimer: Double = 0
    public var isPaused: Bool = false

    public let highScoreStore: HighScoreStore

    // Firing & timers
    private var fireCooldown: Double = 0
    private var fireRequested: Bool = false
    private var sporedropCooldown: Double = 2.0
    private var stiltmiteSpawnTimer: Double = 5.5
    private var blightmothSpawnTimer: Double = 8.0
    private var playerZoneExtraHeadTimer: Double = 5.5
    private var wyrmStepSoundTimer: Double = 0
    private var regenStepCount: Int = 0

    private var nextEntityId: Int = 1
    private var nextChainId: Int = 1
    private var pendingSoundEvents: [GameSoundEvent] = []
    private var pendingHapticEvents: [HapticEvent] = []

    public var currentPalette: GardenPalette {
        GardenPalettes.palette(forWave: wave)
    }

    public var hasActiveStiltmite: Bool { stiltmite != nil }
    public var stiltmitePan: Float {
        guard let stiltmite else { return 0 }
        return Float((stiltmite.pos.x / GridSpec.width) * 2.0 - 1.0)
    }

    public var hasActiveBlightmoth: Bool { blightmoth != nil }
    public var blightmothPan: Float {
        guard let blightmoth else { return 0 }
        return Float((blightmoth.pos.x / GridSpec.width) * 2.0 - 1.0)
    }

    public init(highScoreStore: HighScoreStore = HighScoreStore()) {
        self.highScoreStore = highScoreStore
        self.highScore = highScoreStore.topScore
        self.grid = Array(repeating: Array(repeating: nil, count: GridSpec.cols), count: GridSpec.rows)
        seedInitialPods()
        spawnWaveWyrm(wave: 1)
    }

    public func drainSoundEvents() -> [GameSoundEvent] {
        let events = pendingSoundEvents
        pendingSoundEvents.removeAll(keepingCapacity: true)
        return events
    }

    public func drainHapticEvents() -> [HapticEvent] {
        let events = pendingHapticEvents
        pendingHapticEvents.removeAll(keepingCapacity: true)
        return events
    }

    public func startNewGame() {
        wave = 1
        score = 0
        lives = 3
        nextExtraLifeScore = WyrmScoring.extraLifeInterval
        isPaused = false
        screenShake = 0
        extraLifeFlashTimer = 0
        clearTransientEntities()
        resetGridAndSeed()
        playerPos = GridSpec.tileCenter(col: GridSpec.centerCol, row: 29)
        spawnWaveWyrm(wave: 1)
        sporedropCooldown = 3.0
        stiltmiteSpawnTimer = 5.0
        blightmothSpawnTimer = 9.0
        playerZoneExtraHeadTimer = 5.5
        phase = .playing
    }

    public func returnToTitle() {
        isPaused = false
        clearTransientEntities()
        resetGridAndSeed()
        wave = 1
        spawnWaveWyrm(wave: 1)
        phase = .title
    }

    /// Ends a game early (the F11 key). Returns true when the score makes the high-score table, and the
    /// initials are to be entered; otherwise the caller goes back to the title.
    @discardableResult
    public func endGameEarly() -> Bool {
        isPaused = false
        guard highScoreStore.qualifies(score: score) else { return false }
        clearTransientEntities()
        phase = .highScoreEntry(HighScoreEntryState(score: score, wave: wave))
        return true
    }

    public func togglePause() {
        switch phase {
        case .playing, .playerHit, .regeneratingPods, .waveTransition:
            isPaused.toggle()
        default:
            break
        }
    }

    public func setPlayerPosition(_ rawPos: Vec2) {
        let clamped = clampToPlayerZone(rawPos)
        playerPos = resolvePodCollision(for: clamped)
    }

    public func movePlayer(delta: Vec2) {
        setPlayerPosition(playerPos + delta)
    }

    public func requestFire() {
        fireRequested = true
    }

    // MARK: - High Score Entry Navigation

    public func highScoreMoveChar(delta: Int) {
        guard case .highScoreEntry(var state) = phase else { return }
        let count = HighScoreEntryState.alphabet.count
        let cur = state.letters[state.activeSlot]
        state.letters[state.activeSlot] = ((cur + delta) % count + count) % count
        phase = .highScoreEntry(state)
    }

    public func highScoreNextSlot() {
        guard case .highScoreEntry(var state) = phase else { return }
        if state.activeSlot < 2 {
            state.activeSlot += 1
            phase = .highScoreEntry(state)
        } else {
            highScoreCommit()
        }
    }

    public func highScorePrevSlot() {
        guard case .highScoreEntry(var state) = phase else { return }
        if state.activeSlot > 0 {
            state.activeSlot -= 1
            phase = .highScoreEntry(state)
        }
    }

    public func highScoreTypeChar(_ char: Character) {
        guard case .highScoreEntry(var state) = phase else { return }
        let upper = Character(String(char).uppercased())
        if let idx = HighScoreEntryState.alphabet.firstIndex(of: upper) {
            state.letters[state.activeSlot] = idx
            if state.activeSlot < 2 {
                state.activeSlot += 1
            }
            phase = .highScoreEntry(state)
        }
    }

    public func highScoreBackspace() {
        guard case .highScoreEntry(var state) = phase else { return }
        if state.activeSlot > 0 {
            state.activeSlot -= 1
        }
        state.letters[state.activeSlot] = 0
        phase = .highScoreEntry(state)
    }

    public func highScoreCommit() {
        guard case .highScoreEntry(let state) = phase else { return }
        highScoreStore.record(initials: state.initialsString, score: state.score, wave: state.wave)
        highScore = max(highScore, highScoreStore.topScore)
        phase = .gameOver
    }

    // MARK: - Main Simulation Update

    public func update(dt rawDt: Double, fireHeld: Bool = false) {
        let dt = min(0.05, max(0.0, rawDt))
        if isPaused { return }

        screenShake = max(0, screenShake - dt * 28.0)
        extraLifeFlashTimer = max(0, extraLifeFlashTimer - dt)
        comboTimer = max(0, comboTimer - dt)
        if comboTimer <= 0 { combo = 1 }
        fireCooldown = max(0, fireCooldown - dt)
        updateFloatingScores(dt: dt)
        updateSparks(dt: dt)

        switch phase {
        case .title:
            updateWyrmSegments(dt: dt, isAttract: true)
            if segments.isEmpty {
                spawnWaveWyrm(wave: 1)
            }

        case .playing:
            if (fireHeld || fireRequested) && fireCooldown <= 0 && thorns.count < 2 {
                fireThorn()
            }
            fireRequested = false

            updateThorns(dt: dt)
            updateWyrmSegments(dt: dt, isAttract: false)
            updateSporedrop(dt: dt)
            updateStiltmite(dt: dt)
            updateBlightmoth(dt: dt)
            checkCollisions()

            if case .playing = phase {
                // Extra solo head anti-stall when wyrm reaches player zone
                if segments.contains(where: { $0.row >= GridSpec.playerZoneMinRow }) {
                    playerZoneExtraHeadTimer -= dt
                    if playerZoneExtraHeadTimer <= 0 && segments.count < 22 + GridSpec.wyrmLength - 12 {
                        playerZoneExtraHeadTimer = 6.0
                        let fromLeft = Bool.random()
                        let col = fromLeft ? 0 : (GridSpec.cols - 1)
                        let dir = fromLeft ? 1 : -1
                        let speed = wyrmBaseSpeed(forWave: wave) * 1.18
                        let cid = allocateChainId()
                        segments.append(
                            WyrmSegment(
                                id: allocateId(),
                                col: col,
                                row: GridSpec.playerZoneMinRow,
                                dirX: dir,
                                verticalDir: 1,
                                isHead: true,
                                chainId: cid,
                                orderInChain: 0,
                                speed: speed
                            )
                        )
                    }
                }

                // Wave clear check
                if segments.isEmpty {
                    pendingSoundEvents.append(.waveClear)
                    phase = .waveTransition(timer: 0.75)
                }
            }

        case .playerHit(var timer):
            timer -= dt
            if timer <= 0 {
                regenStepCount = 0
                phase = .regeneratingPods(timer: 0.05)
            } else {
                phase = .playerHit(timer: timer)
            }

        case .regeneratingPods(var timer):
            timer -= dt
            if timer <= 0 {
                if regenerateNextPod() {
                    regenStepCount += 1
                    pendingSoundEvents.append(.podRegen(step: regenStepCount))
                    phase = .regeneratingPods(timer: 0.055)
                } else {
                    finishDeathCycle()
                }
            } else {
                phase = .regeneratingPods(timer: timer)
            }

        case .waveTransition(var timer):
            timer -= dt
            if timer <= 0 {
                wave += 1
                spawnWaveWyrm(wave: wave)
                playerZoneExtraHeadTimer = 5.5
                phase = .playing
            } else {
                phase = .waveTransition(timer: timer)
            }

        case .highScoreEntry, .gameOver:
            break
        }
    }

    // MARK: - Testing Helpers

    public func clearAllForTesting() {
        grid = Array(repeating: Array(repeating: nil, count: GridSpec.cols), count: GridSpec.rows)
        clearTransientEntities()
        wave = 1
        score = 0
        lives = 3
        nextExtraLifeScore = WyrmScoring.extraLifeInterval
        sporedropCooldown = 999
        stiltmiteSpawnTimer = 999
        blightmothSpawnTimer = 999
        playerZoneExtraHeadTimer = 999
        phase = .playing
    }

    public func setPodForTesting(col: Int, row: Int, hp: Int = 4, isPoisoned: Bool = false) {
        guard row >= 0 && row < GridSpec.rows && col >= 0 && col < GridSpec.cols else { return }
        grid[row][col] = Pod(hp: hp, isPoisoned: isPoisoned)
    }

    public func spawnTestWyrm(length: Int, startCol: Int, row: Int, dirX: Int = 1, speed: Double = 8.0) {
        let cid = allocateChainId()
        for i in 0..<length {
            let segCol = max(0, min(GridSpec.cols - 1, startCol - i * dirX))
            segments.append(
                WyrmSegment(
                    id: allocateId(),
                    col: segCol,
                    row: row,
                    dirX: dirX,
                    verticalDir: 1,
                    isHead: i == 0,
                    chainId: cid,
                    orderInChain: i,
                    speed: speed
                )
            )
        }
    }

    public func spawnTestThorn(pos: Vec2) {
        thorns.append(Thorn(id: allocateId(), pos: pos))
    }

    public func spawnTestSporedrop(pos: Vec2, speed: Double = 200.0) {
        sporedrop = Sporedrop(id: allocateId(), pos: pos, speed: speed, hp: 2)
    }

    public func spawnTestStiltmite(pos: Vec2, dirX: Int = 1) {
        stiltmite = Stiltmite(id: allocateId(), pos: pos, dirX: dirX, vel: Vec2(Double(dirX) * 140.0, 90.0), moveTimer: 1.0)
    }

    public func spawnTestBlightmoth(row: Int, pos: Vec2, vx: Double = 140.0) {
        blightmoth = Blightmoth(id: allocateId(), pos: pos, vx: vx, row: row)
    }

    public func addPointsForTesting(_ pts: Int) {
        addPoints(pts)
    }

    public func setLivesForTesting(_ count: Int) {
        lives = max(0, count)
    }

    public func setWaveForTesting(_ w: Int) {
        wave = max(1, w)
    }

    // MARK: - Private Simulation Logic

    private func allocateId() -> Int {
        defer { nextEntityId += 1 }
        return nextEntityId
    }

    private func allocateChainId() -> Int {
        defer { nextChainId += 1 }
        return nextChainId
    }

    private func clearTransientEntities() {
        thorns.removeAll()
        segments.removeAll()
        sporedrop = nil
        stiltmite = nil
        blightmoth = nil
        floatingScores.removeAll()
        sparks.removeAll()
        fireRequested = false
    }

    private func resetGridAndSeed() {
        grid = Array(repeating: Array(repeating: nil, count: GridSpec.cols), count: GridSpec.rows)
        seedInitialPods()
    }

    private func seedInitialPods() {
        var placed = 0
        var attempts = 0
        // 46 pods on the classic 30-column field, scaled with the field's area.
        let target = Int((46.0 * GridSpec.widthFactor).rounded())
        while placed < target && attempts < target * 9 {
            attempts += 1
            let col = Int.random(in: 0..<GridSpec.cols)
            let row = Int.random(in: 2...28)
            // Keep player initial spawn tile & immediate column clear
            if row >= 27 && abs(col - GridSpec.centerCol) <= 1 { continue }
            if grid[row][col] == nil {
                grid[row][col] = Pod(hp: 4, isPoisoned: false)
                placed += 1
            }
        }
    }

    public func podCountInPlayerZone() -> Int {
        var count = 0
        for row in GridSpec.playerZoneMinRow...GridSpec.fieldMaxRow {
            for col in 0..<GridSpec.cols {
                if grid[row][col] != nil {
                    count += 1
                }
            }
        }
        return count
    }

    private func wyrmBaseSpeed(forWave wave: Int) -> Double {
        min(16.5, 7.6 + Double(wave - 1) * 0.65) // tiles per second
    }

    private func spawnWaveWyrm(wave: Int) {
        segments.removeAll()
        let cycleIndex = (max(1, wave) - 1) % 12
        let soloHeads = cycleIndex
        let chainLength = GridSpec.wyrmLength - soloHeads
        let baseSpeed = wyrmBaseSpeed(forWave: wave)

        // Main chain starts at top center moving left or right
        let chainId = allocateChainId()
        let startCol = GridSpec.centerCol
        let dir = Bool.random() ? 1 : -1
        for i in 0..<chainLength {
            segments.append(
                WyrmSegment(
                    id: allocateId(),
                    col: startCol,
                    row: GridSpec.fieldMinRow,
                    dirX: dir,
                    verticalDir: 1,
                    isHead: i == 0,
                    chainId: chainId,
                    orderInChain: i,
                    speed: baseSpeed
                )
            )
            // Each follower waits one more tile before setting off, so the chain trails out behind its head
            // instead of moving as a single stacked lump.
            segments[segments.count - 1].moveProgress = 1.0 - Double(i)
        }

        // Additional solo fast heads on Wave 2+
        for i in 0..<soloHeads {
            let soloCol = (i * 5 + 3) % GridSpec.cols
            let soloDir = (i % 2 == 0) ? 1 : -1
            let soloChainId = allocateChainId()
            segments.append(
                WyrmSegment(
                    id: allocateId(),
                    col: soloCol,
                    row: GridSpec.fieldMinRow,
                    dirX: soloDir,
                    verticalDir: 1,
                    isHead: true,
                    chainId: soloChainId,
                    orderInChain: 0,
                    speed: baseSpeed * 1.14
                )
            )
        }
    }

    private func fireThorn() {
        fireCooldown = 0.08
        let thornPos = Vec2(playerPos.x, playerPos.y - 12.0)
        thorns.append(Thorn(id: allocateId(), pos: thornPos))
        let pan = Float((playerPos.x / GridSpec.width) * 2.0 - 1.0)
        pendingSoundEvents.append(.thornFire(x: pan))
        pendingHapticEvents.append(.shot)
    }

    private func clampToPlayerZone(_ pos: Vec2) -> Vec2 {
        let minX = GridSpec.tileSize * 0.5
        let maxX = GridSpec.width - GridSpec.tileSize * 0.5
        let minY = Double(GridSpec.playerZoneMinRow) * GridSpec.tileSize + GridSpec.tileSize * 0.5
        let maxY = Double(GridSpec.playerZoneMaxRow) * GridSpec.tileSize + GridSpec.tileSize * 0.5
        return Vec2(min(maxX, max(minX, pos.x)), min(maxY, max(minY, pos.y)))
    }

    private func resolvePodCollision(for pos: Vec2) -> Vec2 {
        var resolved = pos
        let playerRadius = 9.0
        let mushHalf = GridSpec.tileSize * 0.44
        let gp = GridSpec.gridPos(for: resolved)

        for r in max(GridSpec.playerZoneMinRow, gp.row - 1)...min(GridSpec.playerZoneMaxRow, gp.row + 1) {
            for c in max(0, gp.col - 1)...min(GridSpec.cols - 1, gp.col + 1) {
                guard grid[r][c] != nil else { continue }
                let center = GridSpec.tileCenter(col: c, row: r)
                let minDist = playerRadius + mushHalf
                let dx = resolved.x - center.x
                let dy = resolved.y - center.y
                if abs(dx) < minDist && abs(dy) < minDist {
                    let overlapX = minDist - abs(dx)
                    let overlapY = minDist - abs(dy)
                    if overlapX < overlapY {
                        resolved.x += dx >= 0 ? overlapX : -overlapX
                    } else {
                        resolved.y += dy >= 0 ? overlapY : -overlapY
                    }
                }
            }
        }
        return clampToPlayerZone(resolved)
    }

    private func updateThorns(dt: Double) {
        for idx in thorns.indices.reversed() {
            thorns[idx].pos.y -= thorns[idx].speed * dt
            if thorns[idx].pos.y < Double(GridSpec.fieldMinRow) * GridSpec.tileSize {
                thorns.remove(at: idx)
            }
        }
    }

    private func updateWyrmSegments(dt: Double, isAttract: Bool) {
        var stepped = false
        for idx in segments.indices {
            segments[idx].legPhase += dt * segments[idx].speed * 2.2
            segments[idx].moveProgress += segments[idx].speed * dt
            if segments[idx].moveProgress >= 1.0 {
                stepped = true
                segments[idx].moveProgress -= 1.0
                segments[idx].col = segments[idx].targetCol
                segments[idx].row = segments[idx].targetRow
                advanceSegmentTarget(&segments[idx], isAttract: isAttract)
            }
        }

        if stepped && !isAttract && !segments.isEmpty {
            wyrmStepSoundTimer -= dt
            if wyrmStepSoundTimer <= 0 {
                wyrmStepSoundTimer = 0.085
                let pitch = Float(min(1.6, 0.8 + Double(GridSpec.wyrmLength - min(GridSpec.wyrmLength, segments.count)) * 0.06 * 12 / Double(GridSpec.wyrmLength)))
                pendingSoundEvents.append(.wyrmStep(pitch: pitch))
            }
        }
    }

    private func advanceSegmentTarget(_ seg: inout WyrmSegment, isAttract: Bool) {
        if seg.isPoisonedPlunge {
            if seg.row >= GridSpec.playerZoneMinRow {
                seg.isPoisonedPlunge = false
                seg.verticalDir = 1
            } else {
                seg.dirX = -seg.dirX
                seg.targetCol = seg.col
                seg.targetRow = seg.row + 1
                return
            }
        }

        let maxRow = isAttract ? 24 : GridSpec.playerZoneMaxRow
        let nextCol = seg.col + seg.dirX
        let outOfBounds = (nextCol < 0 || nextCol >= GridSpec.cols)
        let blockedPod: Pod? = outOfBounds ? nil : grid[seg.row][nextCol]

        if outOfBounds || blockedPod != nil {
            if let mush = blockedPod, mush.isPoisoned && !isAttract {
                seg.isPoisonedPlunge = true
                seg.targetCol = seg.col
                seg.targetRow = min(maxRow, seg.row + 1)
                return
            }

            seg.dirX = -seg.dirX
            var nextRow = seg.row + seg.verticalDir
            if nextRow > maxRow {
                seg.verticalDir = -1
                nextRow = seg.row - 1
            } else if seg.verticalDir < 0 && nextRow < GridSpec.playerZoneMinRow && !isAttract {
                seg.verticalDir = 1
                nextRow = seg.row + 1
            } else if isAttract && nextRow < GridSpec.fieldMinRow {
                seg.verticalDir = 1
                nextRow = seg.row + 1
            }
            seg.targetCol = seg.col
            seg.targetRow = max(GridSpec.fieldMinRow, min(maxRow, nextRow))
        } else {
            seg.targetCol = nextCol
            seg.targetRow = seg.row
        }
    }

    private func updateSporedrop(dt: Double) {
        if var active = sporedrop {
            active.wingPhase += dt * 24.0
            active.pos.y += active.speed * dt
            let gp = GridSpec.gridPos(for: active.pos)
            if gp.row > active.lastDropRow && gp.row >= 2 && gp.row <= 28 {
                active.lastDropRow = gp.row
                if grid[gp.row][gp.col] == nil && Double.random(in: 0...1) < 0.34 {
                    grid[gp.row][gp.col] = Pod(hp: 4, isPoisoned: false)
                }
            }
            if active.pos.y > GridSpec.height - GridSpec.tileSize {
                sporedrop = nil
                sporedropCooldown = 3.2
            } else {
                sporedrop = active
            }
        } else if wave >= 2 {
            sporedropCooldown -= dt
            if sporedropCooldown <= 0 && podCountInPlayerZone() < Int((5 * GridSpec.widthFactor).rounded()) {
                let col = Int.random(in: 1..<(GridSpec.cols - 1))
                let startPos = GridSpec.tileCenter(col: col, row: GridSpec.fieldMinRow)
                sporedrop = Sporedrop(id: allocateId(), pos: startPos, speed: 215.0 + Double(wave) * 8.0, hp: 2)
                sporedropCooldown = 4.0
            }
        }
    }

    private func updateStiltmite(dt: Double) {
        if var sp = stiltmite {
            sp.legPhase += dt * 22.0
            sp.moveTimer -= dt
            sp.pos = sp.pos + sp.vel * dt

            // Bounce vertically inside the lower playfield
            let minY = Double(GridSpec.playerZoneMinRow - 5) * GridSpec.tileSize
            let maxY = Double(GridSpec.playerZoneMaxRow) * GridSpec.tileSize + 8.0
            if sp.pos.y < minY {
                sp.pos.y = minY
                sp.vel.y = abs(sp.vel.y)
            } else if sp.pos.y > maxY {
                sp.pos.y = maxY
                sp.vel.y = -abs(sp.vel.y)
            }

            if sp.moveTimer <= 0 {
                sp.moveTimer = Double.random(in: 0.22...0.55)
                sp.isVerticalMove = Double.random(in: 0...1) < 0.35
                let speed = 135.0 + min(85.0, Double(wave) * 10.0)
                let vy = (Bool.random() ? 1.0 : -1.0) * speed * Double.random(in: 0.7...1.1)
                let vx = sp.isVerticalMove ? 0.0 : Double(sp.dirX) * speed * Double.random(in: 0.75...1.1)
                sp.vel = Vec2(vx, vy)
            }

            // Eat pods touched
            let gp = GridSpec.gridPos(for: sp.pos)
            if gp.row >= GridSpec.fieldMinRow && gp.row <= GridSpec.fieldMaxRow {
                grid[gp.row][gp.col] = nil
            }

            if (sp.dirX > 0 && sp.pos.x > GridSpec.width + 24.0) || (sp.dirX < 0 && sp.pos.x < -24.0) {
                stiltmite = nil
                stiltmiteSpawnTimer = Double.random(in: 4.5...8.5)
            } else {
                stiltmite = sp
            }
        } else {
            stiltmiteSpawnTimer -= dt
            if stiltmiteSpawnTimer <= 0 {
                let fromLeft = Bool.random()
                let startX = fromLeft ? -18.0 : GridSpec.width + 18.0
                let startY = Double.random(in: 540...690)
                let dirX = fromLeft ? 1 : -1
                stiltmite = Stiltmite(
                    id: allocateId(),
                    pos: Vec2(startX, startY),
                    dirX: dirX,
                    vel: Vec2(Double(dirX) * 145.0, -95.0),
                    moveTimer: 0.35
                )
            }
        }
    }

    private func updateBlightmoth(dt: Double) {
        if var sc = blightmoth {
            sc.animPhase += dt * 16.0
            sc.pos.x += sc.vx * dt
            let gp = GridSpec.gridPos(for: sc.pos)
            if gp.col >= 0 && gp.col < GridSpec.cols && sc.row >= 0 && sc.row < GridSpec.rows {
                if var mush = grid[sc.row][gp.col] {
                    mush.isPoisoned = true
                    grid[sc.row][gp.col] = mush
                }
            }

            if (sc.vx > 0 && sc.pos.x > GridSpec.width + 26.0) || (sc.vx < 0 && sc.pos.x < -26.0) {
                blightmoth = nil
                blightmothSpawnTimer = Double.random(in: 7.0...13.0)
            } else {
                blightmoth = sc
            }
        } else if wave >= 3 {
            blightmothSpawnTimer -= dt
            if blightmothSpawnTimer <= 0 {
                let fromLeft = Bool.random()
                let row = Int.random(in: 4...21)
                let startX = fromLeft ? -22.0 : GridSpec.width + 22.0
                let startY = GridSpec.tileCenter(col: 0, row: row).y
                let speed = 135.0 + min(75.0, Double(wave - 3) * 8.0)
                blightmoth = Blightmoth(
                    id: allocateId(),
                    pos: Vec2(startX, startY),
                    vx: fromLeft ? speed : -speed,
                    row: row
                )
            }
        }
    }

    private func checkCollisions() {
        // 1. Thorn hits
        for dIdx in thorns.indices.reversed() {
            let thornPos = thorns[dIdx].pos
            var consumed = false

            // 1a. Wyrm segments
            if let sIdx = segments.firstIndex(where: { $0.pos.distance(to: thornPos) < 14.5 }) {
                let hit = segments[sIdx]
                // Chain hits: each wyrm hit inside the combo window raises the multiplier.
                if comboTimer > 0 { combo = min(WyrmScoring.maxCombo, combo + 1) } else { combo = 1 }
                comboTimer = WyrmScoring.comboWindow
                let pts = (hit.isHead ? WyrmScoring.wyrmHead : WyrmScoring.wyrmBody) * combo
                addPoints(pts)
                if combo > 1 {
                    floatingScores.append(FloatingScore(pos: hit.pos, text: "\(pts) x\(combo)", color: currentPalette.hudAccent))
                }

                let pan = Float((hit.pos.x / GridSpec.width) * 2.0 - 1.0)
                pendingSoundEvents.append(.wyrmHit(isHead: hit.isHead, x: pan))
                pendingHapticEvents.append(.kill(heavy: hit.isHead))
                emitSparks(
                    at: hit.pos,
                    count: hit.isHead ? 16 : 10,
                    color: hit.isHead ? currentPalette.wyrmHead : currentPalette.wyrmBody
                )

                // Plant pod at destroyed segment's tile
                let dropRow = max(GridSpec.fieldMinRow, min(GridSpec.fieldMaxRow, hit.row))
                let dropCol = max(0, min(GridSpec.cols - 1, hit.col))
                if grid[dropRow][dropCol] == nil {
                    grid[dropRow][dropCol] = Pod(hp: 4, isPoisoned: false)
                }

                // Promote trailing segment in same chain to a new head
                let oldChain = hit.chainId
                let oldOrder = hit.orderInChain
                let newChain = allocateChainId()
                for i in segments.indices where segments[i].chainId == oldChain && segments[i].orderInChain > oldOrder {
                    segments[i].chainId = newChain
                    if segments[i].orderInChain == oldOrder + 1 {
                        segments[i].isHead = true
                    }
                }

                segments.remove(at: sIdx)
                consumed = true
            }

            // 1b. Stiltmite
            if !consumed, let sp = stiltmite, sp.pos.distance(to: thornPos) < 18.0 {
                let dist = sp.pos.distance(to: playerPos)
                let pts: Int
                if dist < 95.0 {
                    pts = WyrmScoring.stiltmiteClose
                } else if dist < 190.0 {
                    pts = WyrmScoring.stiltmiteMedium
                } else {
                    pts = WyrmScoring.stiltmiteFar
                }
                addPoints(pts)
                floatingScores.append(FloatingScore(pos: sp.pos, text: "\(pts)", color: currentPalette.hudAccent))
                emitSparks(at: sp.pos, count: 22, color: currentPalette.stiltmiteColor)
                let pan = Float((sp.pos.x / GridSpec.width) * 2.0 - 1.0)
                pendingSoundEvents.append(.stiltmiteKilled(points: pts, x: pan))
                pendingHapticEvents.append(.kill(heavy: true))
                stiltmite = nil
                stiltmiteSpawnTimer = Double.random(in: 5.0...9.0)
                consumed = true
            }

            // 1c. Sporedrop
            if !consumed, var fl = sporedrop, fl.pos.distance(to: thornPos) < 15.0 {
                let pan = Float((fl.pos.x / GridSpec.width) * 2.0 - 1.0)
                fl.hp -= 1
                if fl.hp <= 0 {
                    addPoints(WyrmScoring.sporedrop)
                    emitSparks(at: fl.pos, count: 16, color: currentPalette.sporedropColor)
                    pendingSoundEvents.append(.sporedropKilled(x: pan))
                    pendingHapticEvents.append(.kill(heavy: true))
                    sporedrop = nil
                    sporedropCooldown = 3.5
                } else {
                    fl.speed *= 2.0
                    emitSparks(at: fl.pos, count: 8, color: currentPalette.sporedropColor)
                    pendingSoundEvents.append(.sporedropHit(x: pan))
                    sporedrop = fl
                }
                consumed = true
            }

            // 1d. Blightmoth
            if !consumed, let sc = blightmoth, sc.pos.distance(to: thornPos) < 18.0 {
                addPoints(WyrmScoring.blightmoth)
                floatingScores.append(FloatingScore(pos: sc.pos, text: "\(WyrmScoring.blightmoth)", color: currentPalette.blightmothColor))
                emitSparks(at: sc.pos, count: 24, color: currentPalette.blightmothColor)
                let pan = Float((sc.pos.x / GridSpec.width) * 2.0 - 1.0)
                pendingSoundEvents.append(.blightmothKilled(x: pan))
                pendingHapticEvents.append(.kill(heavy: true))
                blightmoth = nil
                blightmothSpawnTimer = Double.random(in: 7.5...13.0)
                consumed = true
            }

            // 1e. Pod
            if !consumed {
                let gp = GridSpec.gridPos(for: thornPos)
                if gp.row >= GridSpec.fieldMinRow && gp.row <= GridSpec.fieldMaxRow,
                   var mush = grid[gp.row][gp.col] {
                    let center = GridSpec.tileCenter(col: gp.col, row: gp.row)
                    if thornPos.distance(to: center) < 14.0 {
                        let pan = Float((center.x / GridSpec.width) * 2.0 - 1.0)
                        mush.hp -= 1
                        if mush.hp <= 0 {
                            grid[gp.row][gp.col] = nil
                            addPoints(WyrmScoring.podDestroyed)
                            pendingSoundEvents.append(.podDestroyed(x: pan))
                            emitSparks(at: center, count: 6, color: currentPalette.podCap)
                        } else {
                            grid[gp.row][gp.col] = mush
                            pendingSoundEvents.append(.podHit(x: pan))
                        }
                        consumed = true
                    }
                }
            }

            if consumed {
                thorns.remove(at: dIdx)
            }
        }

        // 2. Player hazard collisions
        let hitWyrm = segments.contains(where: { $0.pos.distance(to: playerPos) < 16.5 })
        let hitStiltmite = stiltmite.map { $0.pos.distance(to: playerPos) < 19.0 } ?? false
        let hitSporedrop = sporedrop.map { $0.pos.distance(to: playerPos) < 16.5 } ?? false

        if hitWyrm || hitStiltmite || hitSporedrop {
            triggerPlayerDeath()
        }
    }

    private func triggerPlayerDeath() {
        let pan = Float((playerPos.x / GridSpec.width) * 2.0 - 1.0)
        pendingSoundEvents.append(.playerDeath(x: pan))
        pendingHapticEvents.append(.playerDeath)
        emitSparks(at: playerPos, count: 36, color: currentPalette.playerBody)
        screenShake = 11.0
        thorns.removeAll()
        stiltmite = nil
        sporedrop = nil
        blightmoth = nil
        phase = .playerHit(timer: 1.0)
    }

    private func regenerateNextPod() -> Bool {
        for row in GridSpec.fieldMinRow...GridSpec.fieldMaxRow {
            for col in 0..<GridSpec.cols {
                if let mush = grid[row][col], (mush.hp < 4 || mush.isPoisoned) {
                    grid[row][col] = Pod(hp: 4, isPoisoned: false)
                    addPoints(WyrmScoring.podRegen)
                    let center = GridSpec.tileCenter(col: col, row: row)
                    emitSparks(at: center, count: 6, color: currentPalette.podCap)
                    return true
                }
            }
        }
        return false
    }

    private func finishDeathCycle() {
        lives -= 1
        if lives > 0 {
            playerPos = GridSpec.tileCenter(col: GridSpec.centerCol, row: 29)
            spawnWaveWyrm(wave: wave)
            sporedropCooldown = 3.0
            stiltmiteSpawnTimer = 5.0
            blightmothSpawnTimer = 8.5
            playerZoneExtraHeadTimer = 5.5
            phase = .playing
        } else {
            segments.removeAll()
            if highScoreStore.qualifies(score: score) {
                phase = .highScoreEntry(HighScoreEntryState(score: score, wave: wave))
            } else {
                phase = .gameOver
            }
        }
    }

    private func addPoints(_ pts: Int) {
        guard pts > 0 else { return }
        score += pts
        if score > highScore {
            highScore = score
        }
        while score >= nextExtraLifeScore {
            if lives < WyrmScoring.maxReserveLives {
                lives += 1
            }
            nextExtraLifeScore += WyrmScoring.extraLifeInterval
            extraLifeFlashTimer = 2.2
            pendingSoundEvents.append(.extraLife)
            pendingHapticEvents.append(.extraLife)
        }
    }

    private func emitSparks(at pos: Vec2, count: Int, color: ColorRGBA) {
        for _ in 0..<count {
            let angle = Double.random(in: 0...(2.0 * .pi))
            let speed = Double.random(in: 45...210)
            sparks.append(
                SparkParticle(
                    pos: pos,
                    vel: Vec2(cos(angle) * speed, sin(angle) * speed),
                    lifetime: Double.random(in: 0.22...0.48),
                    color: color,
                    size: Double.random(in: 2.0...3.4)
                )
            )
        }
    }

    private func updateFloatingScores(dt: Double) {
        for idx in floatingScores.indices.reversed() {
            floatingScores[idx].age += dt
            floatingScores[idx].pos.y -= 24.0 * dt
            if floatingScores[idx].isFinished {
                floatingScores.remove(at: idx)
            }
        }
    }

    private func updateSparks(dt: Double) {
        for idx in sparks.indices.reversed() {
            sparks[idx].age += dt
            if sparks[idx].isFinished {
                sparks.remove(at: idx)
                continue
            }
            sparks[idx].pos = sparks[idx].pos + sparks[idx].vel * dt
        }
    }
}
