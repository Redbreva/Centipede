import Foundation

public struct Pod: Equatable, Sendable {
    public var hp: Int       // 4 down to 1
    public var isPoisoned: Bool

    public init(hp: Int = 4, isPoisoned: Bool = false) {
        self.hp = min(4, max(1, hp))
        self.isPoisoned = isPoisoned
    }
}

public struct WyrmSegment: Equatable, Sendable {
    public let id: Int
    public var col: Int
    public var row: Int
    public var targetCol: Int
    public var targetRow: Int
    public var moveProgress: Double // 0.0 -> 1.0 between (col, row) and (targetCol, targetRow)
    public var dirX: Int            // -1 or +1
    public var verticalDir: Int     // +1 descending, -1 ascending in player zone
    public var isHead: Bool
    public var isPoisonedPlunge: Bool
    public var chainId: Int
    public var orderInChain: Int
    public var speed: Double        // tiles per second
    public var legPhase: Double

    public var pos: Vec2 {
        let from = GridSpec.tileCenter(col: col, row: row)
        let to = GridSpec.tileCenter(col: targetCol, row: targetRow)
        return from + (to - from) * moveProgress
    }

    public init(
        id: Int,
        col: Int,
        row: Int,
        dirX: Int,
        verticalDir: Int = 1,
        isHead: Bool,
        isPoisonedPlunge: Bool = false,
        chainId: Int,
        orderInChain: Int,
        speed: Double
    ) {
        self.id = id
        self.col = col
        self.row = row
        self.targetCol = col
        self.targetRow = row
        self.moveProgress = 1.0 // Ready to pick first target immediately
        self.dirX = dirX >= 0 ? 1 : -1
        self.verticalDir = verticalDir >= 0 ? 1 : -1
        self.isHead = isHead
        self.isPoisonedPlunge = isPoisonedPlunge
        self.chainId = chainId
        self.orderInChain = orderInChain
        self.speed = speed
        self.legPhase = Double(orderInChain) * 0.7
    }
}

public struct Sporedrop: Equatable, Sendable {
    public let id: Int
    public var pos: Vec2
    public var speed: Double
    public var hp: Int
    public var lastDropRow: Int
    public var wingPhase: Double

    public init(id: Int, pos: Vec2, speed: Double = 220.0, hp: Int = 2) {
        self.id = id
        self.pos = pos
        self.speed = speed
        self.hp = hp
        self.lastDropRow = GridSpec.gridPos(for: pos).row
        self.wingPhase = 0
    }
}

public struct Stiltmite: Equatable, Sendable {
    public let id: Int
    public var pos: Vec2
    public var vel: Vec2
    public var dirX: Int
    public var moveTimer: Double
    public var legPhase: Double
    public var isVerticalMove: Bool

    public init(id: Int, pos: Vec2, dirX: Int, vel: Vec2, moveTimer: Double = 0.25) {
        self.id = id
        self.pos = pos
        self.dirX = dirX >= 0 ? 1 : -1
        self.vel = vel
        self.moveTimer = moveTimer
        self.legPhase = 0
        self.isVerticalMove = false
    }
}

public struct Blightmoth: Equatable, Sendable {
    public let id: Int
    public var pos: Vec2
    public var vx: Double
    public var row: Int
    public var animPhase: Double

    public init(id: Int, pos: Vec2, vx: Double, row: Int) {
        self.id = id
        self.pos = pos
        self.vx = vx
        self.row = row
        self.animPhase = 0
    }
}

public struct Thorn: Equatable, Sendable {
    public let id: Int
    public var pos: Vec2
    public let speed: Double

    public init(id: Int, pos: Vec2, speed: Double = 1150.0) {
        self.id = id
        self.pos = pos
        self.speed = speed
    }
}

public struct FloatingScore: Equatable, Sendable {
    public var pos: Vec2
    public let text: String
    public let color: ColorRGBA
    public var age: Double
    public let lifetime: Double

    public var isFinished: Bool { age >= lifetime }

    public init(pos: Vec2, text: String, color: ColorRGBA, lifetime: Double = 0.9) {
        self.pos = pos
        self.text = text
        self.color = color
        self.age = 0
        self.lifetime = lifetime
    }
}

public struct SparkParticle: Equatable, Sendable {
    public var pos: Vec2
    public var vel: Vec2
    public var age: Double
    public let lifetime: Double
    public let color: ColorRGBA
    public let size: Double

    public var isFinished: Bool { age >= lifetime }

    public init(pos: Vec2, vel: Vec2, lifetime: Double, color: ColorRGBA, size: Double = 2.6) {
        self.pos = pos
        self.vel = vel
        self.age = 0
        self.lifetime = lifetime
        self.color = color
        self.size = size
    }
}
