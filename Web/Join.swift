import AppleShims
import CentipedeCore

/// What the page and the tests ask of this game (see BBCGameKit/Web/Sources/Game/WebMain.swift).
extension WebGame {
    /// True while initials are being typed, when the number keys are letters of a name and not function keys.
    var isTyping: Bool { if case .highScoreEntry = scene.engine.phase { return true }; return false }

    func testState(_ which: Int32) -> Double {
        let e = scene.engine
        switch which {
        case 0: return Double(e.score)
        case 1: return Double(e.lives)
        case 2: return Double(e.wave)
        case 3: return Double(e.segments.count)
        case 4:
            switch e.phase {
            case .title: return 0
            case .playing, .playerHit, .regeneratingPods, .waveTransition: return 1
            case .highScoreEntry: return 2
            case .gameOver: return 3
            }
        case 6: return e.isPaused ? 1 : 0
        default: return e.playerPos.x
        }
    }

    /// 0 adds points, 1 sets the lives left, 2 the wave, 3 sends out the three other creatures.
    func testSet(_ which: Int32, _ value: Int) {
        if which == 0 { scene.engine.addPointsForTesting(value) }
        if which == 1 { scene.engine.setLivesForTesting(value) }
        if which == 2 { scene.engine.setWaveForTesting(value) }
        if which == 3 {
            scene.engine.spawnTestStiltmite(pos: Vec2(380, 640))
            scene.engine.spawnTestSporedrop(pos: Vec2(760, 200))
            scene.engine.spawnTestBlightmoth(row: 12, pos: GridSpec.tileCenter(col: 10, row: 12), vx: 120)
        }
    }
}
