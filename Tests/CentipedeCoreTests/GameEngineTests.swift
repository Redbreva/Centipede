import XCTest
@testable import CentipedeCore

final class GameEngineTests: XCTestCase {

    private func makeTempStore() -> (HighScoreStore, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CentipedeTests-\(UUID().uuidString)", isDirectory: true)
        return (HighScoreStore(fileURL: dir.appendingPathComponent("highscores.json")), dir)
    }

    func testMushroomFourHitErosionAndDestructionScore() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.spawnTestCentipede(length: 1, startCol: 0, row: 1, dirX: 1, speed: 0)
        engine.setMushroomForTesting(col: 10, row: 10, hp: 4, isPoisoned: false)

        let mCenter = GridSpec.tileCenter(col: 10, row: 10)
        for expectedHP in [3, 2, 1] {
            engine.spawnTestDart(pos: mCenter + Vec2(0, 6))
            engine.update(dt: 1.0 / 120.0)
            XCTAssertEqual(engine.grid[10][10]?.hp, expectedHP)
            XCTAssertEqual(engine.score, 0)
        }

        // 4th hit destroys mushroom and awards 1 point
        engine.spawnTestDart(pos: mCenter + Vec2(0, 6))
        engine.update(dt: 1.0 / 120.0)
        XCTAssertNil(engine.grid[10][10])
        XCTAssertEqual(engine.score, 1)
    }

    func testCentipedeSplittingPlantsMushroomAndPromotesNewHead() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.spawnTestCentipede(length: 4, startCol: 12, row: 10, dirX: 1, speed: 0.0)
        XCTAssertEqual(engine.segments.filter(\.isHead).count, 1)

        // Shoot segment at index 1 (body segment at col 11)
        let bodyPos = engine.segments[1].pos
        engine.spawnTestDart(pos: bodyPos)
        engine.update(dt: 1.0 / 120.0)

        XCTAssertEqual(engine.score, CentipedeScoring.centipedeBody)
        XCTAssertEqual(engine.segments.count, 3)
        // Trailing segment (was index 2) must now be promoted to Head
        XCTAssertEqual(engine.segments.filter(\.isHead).count, 2)
        XCTAssertNotNil(engine.grid[10][11])

        // Shoot head segment -> 100 pts
        let headPos = engine.segments.first(where: \.isHead)!.pos
        engine.spawnTestDart(pos: headPos)
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.score, CentipedeScoring.centipedeBody + CentipedeScoring.centipedeHead)
    }

    func testPoisonedMushroomCausesCentipedePlungeToPlayerZone() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.setMushroomForTesting(col: 13, row: 10, hp: 4, isPoisoned: true)
        engine.spawnTestCentipede(length: 1, startCol: 12, row: 10, dirX: 1, speed: 12.0)

        for _ in 0..<180 {
            engine.update(dt: 1.0 / 60.0)
            if let seg = engine.segments.first, seg.row >= GridSpec.playerZoneMinRow {
                break
            }
        }

        guard let seg = engine.segments.first else {
            XCTFail("Expected centipede segment")
            return
        }
        XCTAssertGreaterThanOrEqual(seg.row, GridSpec.playerZoneMinRow)
    }

    func testFleaTwoHitBehaviorDoublesSpeedThenKillsFor200() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.spawnTestCentipede(length: 1, startCol: 0, row: 1, dirX: 1, speed: 0)
        let fPos = Vec2(200, 200)
        engine.spawnTestFlea(pos: fPos, speed: 180.0)

        // First hit halves HP and doubles speed
        engine.spawnTestDart(pos: fPos + Vec2(0, 4))
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.flea?.hp, 1)
        XCTAssertEqual(engine.flea?.speed, 360.0)
        XCTAssertEqual(engine.score, 0)

        // Second hit kills for 200 points
        let fPos2 = engine.flea!.pos
        engine.spawnTestDart(pos: fPos2 + Vec2(0, 4))
        engine.update(dt: 1.0 / 120.0)
        XCTAssertNil(engine.flea)
        XCTAssertEqual(engine.score, CentipedeScoring.flea)
    }

    func testSpiderDistanceBasedScoringAndMushroomEating() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.spawnTestCentipede(length: 1, startCol: 0, row: 1, dirX: 1, speed: 0)
        engine.setPlayerPosition(GridSpec.tileCenter(col: 14, row: 29))

        // Far spider (> 190 px) -> 300 pts
        let farPos = Vec2(100, 560)
        engine.spawnTestSpider(pos: farPos)
        engine.spawnTestDart(pos: farPos)
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.score, CentipedeScoring.spiderFar)

        // Medium spider (95..<190 px) -> 600 pts
        let medPos = engine.playerPos + Vec2(130, -40)
        engine.spawnTestSpider(pos: medPos)
        engine.spawnTestDart(pos: medPos)
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.score, CentipedeScoring.spiderFar + CentipedeScoring.spiderMedium)

        // Close spider (< 95 px) -> 900 pts
        let closePos = engine.playerPos + Vec2(35, -35)
        engine.spawnTestSpider(pos: closePos)
        engine.spawnTestDart(pos: closePos)
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.score, CentipedeScoring.spiderFar + CentipedeScoring.spiderMedium + CentipedeScoring.spiderClose)

        // Mushroom eating
        engine.setMushroomForTesting(col: 5, row: 27, hp: 4, isPoisoned: false)
        let mPos = GridSpec.tileCenter(col: 5, row: 27)
        engine.spawnTestSpider(pos: mPos)
        engine.update(dt: 1.0 / 120.0)
        XCTAssertNil(engine.grid[27][5])
    }

    func testScorpionPoisonsMushroomsAndAwards1000Points() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.spawnTestCentipede(length: 1, startCol: 0, row: 1, dirX: 1, speed: 0)
        engine.setMushroomForTesting(col: 10, row: 12, hp: 4, isPoisoned: false)
        let scPos = GridSpec.tileCenter(col: 10, row: 12)
        engine.spawnTestScorpion(row: 12, pos: scPos, vx: 120.0)

        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.grid[12][10]?.isPoisoned, true)

        engine.spawnTestDart(pos: engine.scorpion!.pos)
        engine.update(dt: 1.0 / 120.0)
        XCTAssertNil(engine.scorpion)
        XCTAssertEqual(engine.score, CentipedeScoring.scorpion)
    }

    func testPlayerDeathRegeneratesMushroomsAndFinalLifeEndsGame() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.setLivesForTesting(2)
        engine.setMushroomForTesting(col: 8, row: 10, hp: 2, isPoisoned: true)
        engine.setMushroomForTesting(col: 9, row: 10, hp: 3, isPoisoned: false)

        // Trigger death via colliding centipede
        engine.spawnTestCentipede(length: 1, startCol: 14, row: 29, dirX: 1, speed: 0)
        // Put player directly at centipede position
        engine.setPlayerPosition(engine.segments[0].pos)
        engine.update(dt: 1.0 / 60.0)

        guard case .playerHit = engine.phase else {
            XCTFail("Expected .playerHit phase")
            return
        }

        // Advance through playerHit + mushroom regeneration -> back to .playing with 1 life
        for _ in 0..<240 {
            engine.update(dt: 1.0 / 60.0)
            if case .playing = engine.phase { break }
        }

        XCTAssertEqual(engine.phase, .playing)
        XCTAssertEqual(engine.lives, 1)
        XCTAssertEqual(engine.grid[10][8]?.hp, 4)
        XCTAssertEqual(engine.grid[10][8]?.isPoisoned, false)
        XCTAssertEqual(engine.grid[10][9]?.hp, 4)
        XCTAssertEqual(engine.score, CentipedeScoring.mushroomRegen * 2)

        // Lose final life -> enters highScoreEntry (since score > 0) or gameOver
        engine.spawnTestCentipede(length: 1, startCol: 14, row: 29, dirX: 1, speed: 0)
        engine.setPlayerPosition(GridSpec.tileCenter(col: 14, row: 29))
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

    func testExtraLifeAwardedAt12000Points() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        XCTAssertEqual(engine.lives, 3)

        engine.addPointsForTesting(12_100)
        XCTAssertEqual(engine.lives, 4)
        XCTAssertTrue(engine.drainSoundEvents().contains(.extraLife))
    }

    func testWaveClearsWhenAllSegmentsDestroyedAndAdvancesWave() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearAllForTesting()
        engine.setWaveForTesting(1)
        engine.spawnTestCentipede(length: 1, startCol: 14, row: 10, dirX: 1, speed: 0)

        engine.spawnTestDart(pos: engine.segments[0].pos + Vec2(0, 6))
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
        XCTAssertEqual(engine.segments.count, 12)
    }

    func testHighScoreStorePersistsSortsAndCapsAtEight() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        store.record(initials: "AAA", score: 25_000, wave: 9)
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
