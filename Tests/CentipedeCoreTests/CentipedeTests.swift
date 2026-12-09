import XCTest
@testable import CentipedeCore

final class CentipedeTests: XCTestCase {

    private func makeTempStore() -> (HighScoreStore, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("WyrmTests-\(UUID().uuidString)", isDirectory: true)
        return (HighScoreStore(fileURL: dir.appendingPathComponent("highscores.json")), dir)
    }

    func testPodFourHitErosionAndDestructionScore() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.spawnTestWyrm(length: 1, startCol: 0, row: 1, dirX: 1, speed: 0)
        engine.setPodForTesting(col: 10, row: 10, hp: 4, isPoisoned: false)

        let mCenter = GridSpec.tileCenter(col: 10, row: 10)
        for expectedHP in [3, 2, 1] {
            engine.spawnTestThorn(pos: mCenter + Vec2(0, 6))
            engine.update(dt: 1.0 / 120.0)
            XCTAssertEqual(engine.grid[10][10]?.hp, expectedHP)
            XCTAssertEqual(engine.score, 0)
        }

        // 4th hit destroys the pod
        engine.spawnTestThorn(pos: mCenter + Vec2(0, 6))
        engine.update(dt: 1.0 / 120.0)
        XCTAssertNil(engine.grid[10][10])
        XCTAssertEqual(engine.score, WyrmScoring.podDestroyed)
    }

    func testWyrmSplittingPlantsPodAndPromotesNewHead() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.spawnTestWyrm(length: 4, startCol: 12, row: 10, dirX: 1, speed: 0.0)
        XCTAssertEqual(engine.segments.filter(\.isHead).count, 1)

        // Shoot segment at index 1 (body segment at col 11)
        let bodyPos = engine.segments[1].pos
        engine.spawnTestThorn(pos: bodyPos)
        engine.update(dt: 1.0 / 120.0)

        XCTAssertEqual(engine.score, WyrmScoring.wyrmBody)
        XCTAssertEqual(engine.segments.count, 3)
        // Trailing segment (was index 2) must now be promoted to Head
        XCTAssertEqual(engine.segments.filter(\.isHead).count, 2)
        XCTAssertNotNil(engine.grid[10][11])

        // Shoot a head straight after: the chain multiplier doubles it
        let headPos = engine.segments.first(where: \.isHead)!.pos
        engine.spawnTestThorn(pos: headPos)
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.combo, 2)
        XCTAssertEqual(engine.score, WyrmScoring.wyrmBody + WyrmScoring.wyrmHead * 2)
    }

    func testChainMultiplierCapsAndResets() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.spawnTestWyrm(length: 7, startCol: 20, row: 10, dirX: 1, speed: 0.0)
        for _ in 0..<5 {
            let target = engine.segments.last!.pos
            engine.spawnTestThorn(pos: target)
            engine.update(dt: 1.0 / 120.0)
        }
        XCTAssertEqual(engine.combo, WyrmScoring.maxCombo, "the multiplier stops at x4")
        for _ in 0..<120 { engine.update(dt: 1.0 / 120.0) }
        XCTAssertEqual(engine.combo, 1, "a pause in the chain resets it")
    }

    func testPoisonedPodCausesWyrmPlungeToPlayerZone() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.setPodForTesting(col: 13, row: 10, hp: 4, isPoisoned: true)
        engine.spawnTestWyrm(length: 1, startCol: 12, row: 10, dirX: 1, speed: 12.0)

        for _ in 0..<180 {
            engine.update(dt: 1.0 / 60.0)
            if let seg = engine.segments.first, seg.row >= GridSpec.playerZoneMinRow {
                break
            }
        }

        guard let seg = engine.segments.first else {
            XCTFail("Expected wyrm segment")
            return
        }
        XCTAssertGreaterThanOrEqual(seg.row, GridSpec.playerZoneMinRow)
    }

    func testSporedropTwoHitBehaviorDoublesSpeedThenKillsFor200() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.spawnTestWyrm(length: 1, startCol: 0, row: 1, dirX: 1, speed: 0)
        let fPos = Vec2(200, 200)
        engine.spawnTestSporedrop(pos: fPos, speed: 180.0)

        // First hit halves HP and doubles speed
        engine.spawnTestThorn(pos: fPos + Vec2(0, 4))
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.sporedrop?.hp, 1)
        XCTAssertEqual(engine.sporedrop?.speed, 360.0)
        XCTAssertEqual(engine.score, 0)

        // Second hit kills for 200 points
        let fPos2 = engine.sporedrop!.pos
        engine.spawnTestThorn(pos: fPos2 + Vec2(0, 4))
        engine.update(dt: 1.0 / 120.0)
        XCTAssertNil(engine.sporedrop)
        XCTAssertEqual(engine.score, WyrmScoring.sporedrop)
    }

    func testStiltmiteDistanceBasedScoringAndPodEating() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.spawnTestWyrm(length: 1, startCol: 0, row: 1, dirX: 1, speed: 0)
        engine.setPlayerPosition(GridSpec.tileCenter(col: GridSpec.centerCol, row: 29))

        // Far stiltmite (> 190 px)
        let farPos = Vec2(100, 560)
        engine.spawnTestStiltmite(pos: farPos)
        engine.spawnTestThorn(pos: farPos)
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.score, WyrmScoring.stiltmiteFar)

        // Medium stiltmite (95..<190 px)
        let medPos = engine.playerPos + Vec2(130, -40)
        engine.spawnTestStiltmite(pos: medPos)
        engine.spawnTestThorn(pos: medPos)
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.score, WyrmScoring.stiltmiteFar + WyrmScoring.stiltmiteMedium)

        // Close stiltmite (< 95 px)
        let closePos = engine.playerPos + Vec2(35, -35)
        engine.spawnTestStiltmite(pos: closePos)
        engine.spawnTestThorn(pos: closePos)
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.score, WyrmScoring.stiltmiteFar + WyrmScoring.stiltmiteMedium + WyrmScoring.stiltmiteClose)

        // Pod eating
        engine.setPodForTesting(col: 5, row: 27, hp: 4, isPoisoned: false)
        let mPos = GridSpec.tileCenter(col: 5, row: 27)
        engine.spawnTestStiltmite(pos: mPos)
        engine.update(dt: 1.0 / 120.0)
        XCTAssertNil(engine.grid[27][5])
    }

    func testBlightmothPoisonsPodsAndScores() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.spawnTestWyrm(length: 1, startCol: 0, row: 1, dirX: 1, speed: 0)
        engine.setPodForTesting(col: 10, row: 12, hp: 4, isPoisoned: false)
        let scPos = GridSpec.tileCenter(col: 10, row: 12)
        engine.spawnTestBlightmoth(row: 12, pos: scPos, vx: 120.0)

        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.grid[12][10]?.isPoisoned, true)

        engine.spawnTestThorn(pos: engine.blightmoth!.pos)
        engine.update(dt: 1.0 / 120.0)
        XCTAssertNil(engine.blightmoth)
        XCTAssertEqual(engine.score, WyrmScoring.blightmoth)
    }

    func testPlayerDeathRegeneratesPodsAndFinalLifeEndsGame() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.setLivesForTesting(2)
        engine.setPodForTesting(col: 8, row: 10, hp: 2, isPoisoned: true)
        engine.setPodForTesting(col: 9, row: 10, hp: 3, isPoisoned: false)

        // Trigger death via colliding wyrm
        engine.spawnTestWyrm(length: 1, startCol: GridSpec.centerCol, row: 29, dirX: 1, speed: 0)
        // Put player directly at wyrm position
        engine.setPlayerPosition(engine.segments[0].pos)
        engine.update(dt: 1.0 / 60.0)

        guard case .playerHit = engine.phase else {
            XCTFail("Expected .playerHit phase")
            return
        }

        // Advance through playerHit + pod regeneration -> back to .playing with 1 life
        for _ in 0..<240 {
            engine.update(dt: 1.0 / 60.0)
            if case .playing = engine.phase { break }
        }

        XCTAssertEqual(engine.phase, .playing)
        XCTAssertEqual(engine.lives, 1)
        XCTAssertEqual(engine.grid[10][8]?.hp, 4)
        XCTAssertEqual(engine.grid[10][8]?.isPoisoned, false)
        XCTAssertEqual(engine.grid[10][9]?.hp, 4)
        XCTAssertEqual(engine.score, WyrmScoring.podRegen * 2)

        // Lose final life -> enters highScoreEntry (since score > 0) or gameOver
        engine.spawnTestWyrm(length: 1, startCol: GridSpec.centerCol, row: 29, dirX: 1, speed: 0)
        engine.setPlayerPosition(GridSpec.tileCenter(col: GridSpec.centerCol, row: 29))
        var ended = false
        for _ in 0..<240 {
            engine.update(dt: 1.0 / 60.0)
            switch engine.phase {
            case .highScoreEntry, .gameOver:
                ended = true
            default:
                break
            }
            if ended { break }
        }
        XCTAssertTrue(ended, "Expected .highScoreEntry or .gameOver after losing final life, got \(engine.phase)")
    }

    func testExtraLifeAwardedAtFifteenThousand() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        XCTAssertEqual(engine.lives, 3)

        engine.addPointsForTesting(14_900)
        XCTAssertEqual(engine.lives, 3)
        engine.addPointsForTesting(200)
        XCTAssertEqual(engine.lives, 4)
        XCTAssertTrue(engine.drainSoundEvents().contains(.extraLife))
    }

    func testWaveClearsWhenAllSegmentsDestroyedAndAdvancesWave() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.setWaveForTesting(1)
        engine.spawnTestWyrm(length: 1, startCol: 14, row: 10, dirX: 1, speed: 0)

        engine.spawnTestThorn(pos: engine.segments[0].pos + Vec2(0, 6))
        engine.update(dt: 1.0 / 120.0)

        guard case .waveTransition = engine.phase else {
            XCTFail("Expected .waveTransition after clearing wave")
            return
        }

        for _ in 0..<90 {
            engine.update(dt: 1.0 / 60.0)
            if case .playing = engine.phase { break }
        }
        XCTAssertEqual(engine.phase, .playing)
        XCTAssertEqual(engine.wave, 2)
        XCTAssertEqual(engine.segments.count, GridSpec.wyrmLength)
    }

    func testLandscapeFieldSeedsPodsAndWyrmInProportion() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        // The field is landscape, and the counts that fill it scale with its width.
        XCTAssertGreaterThan(GridSpec.width, GridSpec.height)
        XCTAssertEqual(GridSpec.wyrmLength, Int((12.0 * Double(GridSpec.cols) / 30.0).rounded()))

        let engine = GameEngine(highScoreStore: store)
        engine.startNewGame()
        var pods = 0
        for row in 0..<GridSpec.rows {
            for col in 0..<GridSpec.cols where engine.grid[row][col] != nil {
                pods += 1
                XCTAssertTrue((2...28).contains(row), "pods are seeded between rows 2 and 28")
                if row >= 27 { XCTAssertGreaterThan(abs(col - GridSpec.centerCol), 1, "Lumen's start stays clear") }
            }
        }
        XCTAssertEqual(pods, Int((46.0 * GridSpec.widthFactor).rounded()))
        XCTAssertEqual(engine.segments.count, GridSpec.wyrmLength)
        XCTAssertTrue(engine.segments.allSatisfy { $0.col == GridSpec.centerCol && $0.row == GridSpec.fieldMinRow })
        XCTAssertEqual(engine.playerPos, GridSpec.tileCenter(col: GridSpec.centerCol, row: 29))
    }

    func testHighScoreStorePersistsSortsAndCapsAtEight() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        store.record(initials: "AAA", score: 28_000, wave: 9)
        store.record(initials: "BBB", score: 31_500, wave: 11)
        store.record(initials: "LOW", score: 500, wave: 1)

        XCTAssertEqual(store.entries.count, HighScoreStore.maxEntries)
        XCTAssertEqual(store.entries[0].initials, "BBB")
        XCTAssertEqual(store.entries[0].score, 31_500)
        XCTAssertEqual(store.entries[1].initials, "AAA")

        let reloaded = HighScoreStore(fileURL: store.fileURL)
        XCTAssertEqual(reloaded.entries.count, HighScoreStore.maxEntries)
        XCTAssertEqual(reloaded.entries[0].initials, "BBB")
        XCTAssertEqual(reloaded.topScore, 31_500)
    }
}
