import Foundation

public struct HighScoreEntry: Codable, Equatable, Sendable {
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
    public private(set) var entries: [HighScoreEntry]

    public var topScore: Int {
        entries.first?.score ?? 0
    }

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.fileURL = appSupport
                .appendingPathComponent("Blightwyrm", isDirectory: true)
                .appendingPathComponent("highscores.json")
        }
        self.entries = Self.defaultEntries
        load()
    }

    public func qualifies(score: Int) -> Bool {
        guard score > 0 else { return false }
        if entries.count < Self.maxEntries {
            return true
        }
        return score > (entries.last?.score ?? 0)
    }

    @discardableResult
    public func record(initials: String, score: Int, wave: Int) -> [HighScoreEntry] {
        let entry = HighScoreEntry(initials: initials, score: score, wave: wave)
        entries.append(entry)
        entries.sort { lhs, rhs in
            if lhs.score != rhs.score {
                return lhs.score > rhs.score
            }
            return lhs.wave > rhs.wave
        }
        if entries.count > Self.maxEntries {
            entries = Array(entries.prefix(Self.maxEntries))
        }
        save()
        return entries
    }

    public func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            entries = Self.defaultEntries
            return
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoded = try JSONDecoder().decode([HighScoreEntry].self, from: data)
            if !decoded.isEmpty {
                entries = Array(
                    decoded
                        .sorted { $0.score != $1.score ? $0.score > $1.score : $0.wave > $1.wave }
                        .prefix(Self.maxEntries)
                )
            }
        } catch {
            entries = Self.defaultEntries
        }
    }

    public func save() {
        do {
            let dir = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(entries)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // Best-effort local persistence
        }
    }
}
