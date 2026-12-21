import BBCHighScores
import Foundation

public struct HighScoreEntry: BBCHighScoreRecord {
    public let initials: String
    public let score: Int
    public let wave: Int

    public init(initials: String, score: Int, wave: Int) {
        let cleaned = initials
            .uppercased()
            .filter { $0.isLetter || $0.isNumber || $0 == " " }
            .prefix(3)
        self.initials = String(cleaned).padding(toLength: 3, withPad: " ", startingAt: 0)
        self.score = max(0, score)
        self.wave = max(1, wave)
    }
}

public final class HighScoreStore {
    public static let maxEntries = 8

    public static let defaultEntries: [HighScoreEntry] = [
        HighScoreEntry(initials: "LUX", score: 26_000, wave: 8),
        HighScoreEntry(initials: "MOS", score: 21_500, wave: 7),
        HighScoreEntry(initials: "FEN", score: 17_000, wave: 6),
        HighScoreEntry(initials: "IVY", score: 13_500, wave: 5),
        HighScoreEntry(initials: "ROO", score: 10_000, wave: 4),
        HighScoreEntry(initials: "BRY", score: 7_500, wave: 3),
        HighScoreEntry(initials: "ASH", score: 5_000, wave: 2),
        HighScoreEntry(initials: "OAK", score: 2_500, wave: 1)
    ]

    public let fileURL: URL
    private let store: BBCHighScoreStore<HighScoreEntry>

    public var entries: [HighScoreEntry] { store.entries }
    public var topScore: Int { store.highest }

    public init(fileURL: URL? = nil) {
        let resolvedURL = fileURL ?? BBCHighScoreStore<HighScoreEntry>.defaultURL(appFolder: "Centipede")
        self.fileURL = resolvedURL
        self.store = BBCHighScoreStore(
            fileURL: resolvedURL,
            maxEntries: Self.maxEntries,
            defaultHighest: 0,
            seed: Self.defaultEntries,
            prettyPrint: true,
            sort: { $0.score != $1.score ? $0.score > $1.score : $0.wave > $1.wave }
        )
    }

    public func qualifies(score: Int) -> Bool {
        store.qualifies(score)
    }

    @discardableResult
    public func record(initials: String, score: Int, wave: Int) -> [HighScoreEntry] {
        store.insert(HighScoreEntry(initials: initials, score: score, wave: wave))
        return store.entries
    }

    public func load() { store.reload() }
    public func save() { store.save() }
}
