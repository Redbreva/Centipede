import Foundation

public enum GridSpec {
    /// A landscape field (47 x 32 cells of 24 units) that fills the 4:3 picture's width between its score bands.
    public static let cols = 47
    public static let rows = 32
    public static let tileSize: Double = 24.0
    public static let width: Double = Double(cols) * tileSize   // 1128.0
    public static let height: Double = Double(rows) * tileSize  // 768.0
    /// The middle column, where Lumen starts and the wyrm enters.
    public static let centerCol = cols / 2
    /// How much wider the field is than the classic 30-column one; counts that fill the field scale by it.
    public static let widthFactor = Double(cols) / 30.0
    /// The first wave's wyrm: 12 segments on a 30-column field, kept in proportion to the width (19).
    public static let wyrmLength = Int((12.0 * widthFactor).rounded())

    public static let hudRows = 1
    public static let fieldMinRow = 1
    public static let fieldMaxRow = 29
    public static let playerZoneMinRow = 25
    public static let playerZoneMaxRow = 30
    public static let statusRow = 31

    public static func tileCenter(col: Int, row: Int) -> Vec2 {
        Vec2((Double(col) + 0.5) * tileSize, (Double(row) + 0.5) * tileSize)
    }

    public static func gridPos(for point: Vec2) -> GridPos {
        let c = min(cols - 1, max(0, Int(floor(point.x / tileSize))))
        let r = min(rows - 1, max(0, Int(floor(point.y / tileSize))))
        return GridPos(col: c, row: r)
    }
}

public struct GridPos: Equatable, Hashable, Sendable {
    public var col: Int
    public var row: Int

    public init(col: Int, row: Int) {
        self.col = col
        self.row = row
    }
}

public struct Vec2: Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(_ x: Double = 0, _ y: Double = 0) {
        self.x = x
        self.y = y
    }

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Vec2(0, 0)

    public var lengthSquared: Double { x * x + y * y }
    public var length: Double { sqrt(lengthSquared) }

    public func distance(to other: Vec2) -> Double {
        (other - self).length
    }

    public func normalized() -> Vec2 {
        let len = length
        guard len > 1e-9 else { return .zero }
        return Vec2(x / len, y / len)
    }

    public static func + (lhs: Vec2, rhs: Vec2) -> Vec2 {
        Vec2(lhs.x + rhs.x, lhs.y + rhs.y)
    }

    public static func - (lhs: Vec2, rhs: Vec2) -> Vec2 {
        Vec2(lhs.x - rhs.x, lhs.y - rhs.y)
    }

    public static func * (lhs: Vec2, rhs: Double) -> Vec2 {
        Vec2(lhs.x * rhs, lhs.y * rhs)
    }

    public static func * (lhs: Double, rhs: Vec2) -> Vec2 {
        Vec2(lhs * rhs.x, lhs * rhs.y)
    }

    public static func / (lhs: Vec2, rhs: Double) -> Vec2 {
        Vec2(lhs.x / rhs, lhs.y / rhs)
    }
}

public struct ColorRGBA: Equatable, Sendable {
    public var r: Float
    public var g: Float
    public var b: Float
    public var a: Float

    public init(r: Float, g: Float, b: Float, a: Float = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public init(hex: UInt32, alpha: Float = 1.0) {
        self.r = Float((hex >> 16) & 0xFF) / 255.0
        self.g = Float((hex >> 8) & 0xFF) / 255.0
        self.b = Float(hex & 0xFF) / 255.0
        self.a = alpha
    }

    public func scaled(_ factor: Float, alpha: Float? = nil) -> ColorRGBA {
        ColorRGBA(r: r * factor, g: g * factor, b: b * factor, a: alpha ?? a)
    }

    public func withAlpha(_ alpha: Float) -> ColorRGBA {
        ColorRGBA(r: r, g: g, b: b, a: alpha)
    }

    public static let black = ColorRGBA(r: 0, g: 0, b: 0, a: 1)
    public static let white = ColorRGBA(r: 1, g: 1, b: 1, a: 1)
}

public struct HighScoreEntryState: Equatable, Sendable {
    public static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 ")
    public var letters: [Int] = [0, 0, 0]
    public var activeSlot: Int = 0
    public var score: Int
    public var wave: Int

    public init(score: Int, wave: Int) {
        self.score = score
        self.wave = wave
    }

    public var initialsString: String {
        String(letters.map { Self.alphabet[$0] })
    }
}

public enum GamePhase: Equatable, Sendable {
    case title
    case playing
    case playerHit(timer: Double)
    case regeneratingPods(timer: Double)
    case waveTransition(timer: Double)
    case highScoreEntry(HighScoreEntryState)
    case gameOver
}

public enum GameSoundEvent: Equatable, Sendable {
    case thornFire(x: Float)
    case podHit(x: Float)
    case podDestroyed(x: Float)
    case wyrmHit(isHead: Bool, x: Float)
    case sporedropHit(x: Float)
    case sporedropKilled(x: Float)
    case stiltmiteKilled(points: Int, x: Float)
    case blightmothKilled(x: Float)
    case playerDeath(x: Float)
    case podRegen(step: Int)
    case extraLife
    case waveClear
    case wyrmStep(pitch: Float)
}

public enum HapticEvent: Equatable, Sendable {
    case shot
    case kill(heavy: Bool)
    case playerDeath
    case extraLife
}
